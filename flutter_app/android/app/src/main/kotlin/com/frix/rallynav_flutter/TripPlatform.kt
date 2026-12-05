package com.frix.rallynav_flutter

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** History writes, reads and deletes share one queue so a late checkpoint
 * cannot overwrite a finished drive. The list query omits the recorded trace. */
class TripPlatform(context: Context, messenger: BinaryMessenger) {
    private val app = context.applicationContext
    private val prefs = app.getSharedPreferences("flutter_drive_settings", Context.MODE_PRIVATE)
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val history = object : SQLiteOpenHelper(app, "drive_history.db", null, 1) {
        override fun onCreate(db: SQLiteDatabase) {
            db.execSQL("CREATE TABLE trips (id INTEGER PRIMARY KEY, summary TEXT NOT NULL, samples TEXT NOT NULL)")
        }
        override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit
    }
    private val channel = MethodChannel(messenger, "rallynav/trips")
    private var player: MediaPlayer? = null
    private var active = false
    private var speaking = false
    private var closed = false
    private val silence = Runnable { setActive(false) }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getChime" -> result.success(prefs.getBoolean("ae86", false))
                "setChime" -> {
                    val enabled = call.arguments == true
                    prefs.edit().putBoolean("ae86", enabled).apply()
                    if (!enabled) setActive(false)
                    result.success(null)
                }
                "sound" -> {
                    setActive(call.arguments == true && prefs.getBoolean("ae86", false))
                    result.success(null)
                }
                "list", "get", "put", "delete" -> worker.execute {
                    try {
                        val response: Any? = when (call.method) {
                            "list" -> history.readableDatabase.rawQuery("SELECT summary FROM trips ORDER BY id DESC", null).use { c ->
                                buildList { while (c.moveToNext()) add(c.getString(0)) }
                            }
                            "get" -> history.readableDatabase.rawQuery(
                                "SELECT summary, samples FROM trips WHERE id = ?", arrayOf(call.arguments.toString()),
                            ).use { c ->
                                if (c.moveToNext()) mapOf("summary" to c.getString(0), "samples" to c.getString(1)) else null
                            }
                            "put" -> {
                                val values = ContentValues().apply {
                                    put("id", call.argument<Number>("id")!!.toLong())
                                    put("summary", call.argument<String>("summary")!!)
                                    put("samples", call.argument<String>("samples")!!)
                                }
                                history.writableDatabase.replaceOrThrow("trips", null, values)
                                null
                            }
                            else -> {
                                history.writableDatabase.delete("trips", "id = ?", arrayOf(call.arguments.toString()))
                                null
                            }
                        }
                        main.post { if (!closed) result.success(response) }
                    } catch (failure: Exception) {
                        main.post { if (!closed) result.error("trip_history", "No se pudo acceder al historial.", null) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun setSpeaking(value: Boolean) {
        main.post {
            if (!closed) {
                speaking = value
                syncSound()
            }
        }
    }

    private fun setActive(value: Boolean) {
        active = value
        main.removeCallbacks(silence)
        if (value) main.postDelayed(silence, 5000)
        syncSound()
    }

    private fun syncSound() {
        if (active && !speaking) {
            if (player == null) {
                player = MediaPlayer.create(app, R.raw.ae86_speed_chime)?.apply {
                    isLooping = true
                    setVolume(0.45f, 0.45f)
                }
            }
            player?.takeUnless { it.isPlaying }?.start()
        } else {
            player?.takeIf { it.isPlaying }?.apply {
                pause()
                seekTo(0)
            }
        }
    }

    fun close() {
        closed = true
        channel.setMethodCallHandler(null)
        main.removeCallbacks(silence)
        player?.release()
        player = null
        worker.execute { history.close() }
        worker.shutdown()
    }
}
