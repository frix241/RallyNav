package com.frix.rallynav_flutter

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import com.frix.rallynav.platform.audio.MusicPlayer
import com.frix.rallynav.platform.audio.Track
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import java.io.ByteArrayOutputStream

/** Activity and notification share the same playback queue across configuration changes. */
internal object LocalMusic {
    private var instance: MusicPlayer? = null
    fun player(context: Context): MusicPlayer {
        val app = context.applicationContext
        return instance ?: MusicPlayer(app) {
            val intent = Intent(app, LocalPlaybackService::class.java)
            if (Build.VERSION.SDK_INT >= 26) app.startForegroundService(intent)
            else app.startService(intent)
        }.also { player ->
            instance = player
            player.setFolder(preferences(app).getString("tree", null))
        }
    }
    fun preferences(context: Context) = context.getSharedPreferences("music_library", Context.MODE_PRIVATE)
}

class MusicPlugin : FlutterPlugin, ActivityAware, PluginRegistry.ActivityResultListener, EventChannel.StreamHandler {
    private lateinit var context: Context
    private lateinit var commands: MethodChannel
    private lateinit var events: EventChannel
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val coverReaders = Semaphore(2)
    private var activity: ActivityPluginBinding? = null
    private var scanResult: MethodChannel.Result? = null
    private var subscription: Job? = null
    private val player get() = LocalMusic.player(context)

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        commands = MethodChannel(binding.binaryMessenger, "rallynav/music")
        commands.setMethodCallHandler(::command)
        events = EventChannel(binding.binaryMessenger, "rallynav/music/events")
        events.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        subscription?.cancel()
        subscription = scope.launch {
            var tracks: List<Track>? = null
            player.state.collect { s ->
                val message = mutableMapOf<String, Any?>(
                    "index" to s.currentIndex, "playing" to s.isPlaying, "scanning" to s.isScanning,
                    "shuffle" to s.shuffle, "repeat" to s.repeat.name, "position" to s.positionMs,
                    "duration" to s.durationMs, "folder" to s.folderName, "error" to s.error,
                )
                if (tracks !== s.tracks) {
                    tracks = s.tracks
                    message["tracks"] = s.tracks.map { listOf(it.uri, it.title, it.folder) }
                }
                sink.success(message)
            }
        }
    }

    override fun onCancel(arguments: Any?) { subscription?.cancel() }

    private fun command(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "folder" -> {
                val host = activity?.activity
                if (host == null || scanResult != null) {
                    result.error("folder_busy", "El selector de carpetas no está disponible.", null)
                    return
                }
                scanResult = result
                try {
                    host.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION), 7216)
                } catch (_: Exception) {
                    scanResult = null
                    result.error("folder", "No se pudo abrir el selector de carpetas.", null)
                }
                return
            }
            "art" -> {
                val uri = call.arguments as? String
                scope.launch {
                    val data = coverReaders.withPermit {
                        val art = player.artwork(uri)
                        withContext(Dispatchers.Default) {
                            val bytes = art?.bitmap?.let { bitmap ->
                                ByteArrayOutputStream().use { out ->
                                    bitmap.compress(Bitmap.CompressFormat.JPEG, 82, out)
                                    out.toByteArray()
                                }
                            }
                            mapOf("artist" to art?.artist, "album" to art?.album, "bytes" to bytes)
                        }
                    }
                    result.success(data)
                }
                return
            }
            "play" -> {
                val index = player.state.value.tracks.indexOfFirst { it.uri == call.arguments }
                if (index >= 0) player.play(index)
            }
            "toggle" -> player.toggle()
            "previous" -> player.previous()
            "next" -> player.next()
            "rescan" -> player.rescan()
            "shuffle" -> player.toggleShuffle()
            "repeat" -> player.cycleRepeat()
            "seek" -> player.seekTo((call.arguments as Number).toLong())
            else -> { result.notImplemented(); return }
        }
        result.success(null)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != 7216) return false
        val result = scanResult ?: return false
        scanResult = null
        val uri = data?.data
        if (resultCode == Activity.RESULT_OK && uri != null) {
            try {
                context.contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                val prefs = LocalMusic.preferences(context)
                val previous = prefs.getString("tree", null)
                if (previous == uri.toString()) player.rescan()
                else {
                    player.setFolder(uri.toString())
                    prefs.edit().putString("tree", uri.toString()).apply()
                    if (previous != null) runCatching {
                        context.contentResolver.releasePersistableUriPermission(Uri.parse(previous), Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                }
            } catch (_: SecurityException) {
                result.error("permission", "No se pudo conservar el acceso a esa carpeta.", null)
                return true
            }
        }
        result.success(null)
        return true
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding
        binding.addActivityResultListener(this)
    }
    override fun onDetachedFromActivityForConfigChanges() {
        activity?.removeActivityResultListener(this)
        activity = null
    }
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)
    override fun onDetachedFromActivity() {
        onDetachedFromActivityForConfigChanges()
        scanResult?.success(null)
        scanResult = null
    }
    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        scope.cancel()
        events.setStreamHandler(null)
        commands.setMethodCallHandler(null)
    }
}
