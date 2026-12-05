package com.frix.rallynav.platform.audio

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.MediaMetadataRetriever
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Una pista de audio descubierta dentro de la carpeta elegida. */
data class Track(
    val uri: String,
    val title: String,
    val folder: String,
)

data class TrackArtwork(val bitmap: Bitmap?, val artist: String?, val album: String?)

/** Modo de repetición de la lista. */
enum class RepeatMode { OFF, ALL, ONE }

/** Estado observable del reproductor de música. */
data class MusicState(
    val folderName: String? = null,
    val tracks: List<Track> = emptyList(),
    val currentIndex: Int = -1,
    val isPlaying: Boolean = false,
    val isScanning: Boolean = false,
    val shuffle: Boolean = false,
    val repeat: RepeatMode = RepeatMode.OFF,
    val positionMs: Long = 0L,
    val durationMs: Long = 0L,
    val error: String? = null,
) {
    val current: Track? get() = tracks.getOrNull(currentIndex)
}

/**
 * Reproductor de música **local y sin nube**: apunta a una carpeta del teléfono
 * (o tarjeta SD) elegida por el usuario mediante el selector de carpetas del
 * sistema (SAF). No necesita permisos de almacenamiento ni claves de API.
 *
 * Usa el canal multimedia (`USAGE_MEDIA`); la voz del copiloto pide foco
 * transitorio con atenuación, de modo que la música **baja pero no se pausa**
 * mientras el copiloto habla (ver [VoiceOutput]).
 */
class MusicPlayer(
    private val context: Context,
    private val onPlaybackStarted: () -> Unit = {},
) {

    private val prefs = context.getSharedPreferences("rallynav_music", Context.MODE_PRIVATE)
    private val artworkCache = object : LruCache<String, TrackArtwork>(8 * 1024 * 1024) {
        override fun sizeOf(key: String, value: TrackArtwork): Int = value.bitmap?.byteCount ?: 256
    }

    /** Lee carátula y etiquetas solo cuando la pista se ve o se reproduce. */
    suspend fun artwork(uriString: String?): TrackArtwork? = withContext(Dispatchers.IO) {
        if (uriString == null) return@withContext null
        synchronized(artworkCache) { artworkCache.get(uriString) }?.let { return@withContext it }
        val result = runCatching {
            val retriever = MediaMetadataRetriever()
            try {
                retriever.setDataSource(context, Uri.parse(uriString))
                val bytes = retriever.embeddedPicture
                val bitmap = bytes?.let { data ->
                    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    BitmapFactory.decodeByteArray(data, 0, data.size, bounds)
                    var sample = 1
                    while (bounds.outWidth / sample > 512 || bounds.outHeight / sample > 512) sample *= 2
                    BitmapFactory.decodeByteArray(data, 0, data.size,
                        BitmapFactory.Options().apply { inSampleSize = sample })
                }
                TrackArtwork(
                    bitmap,
                    retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST),
                    retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUM),
                )
            } finally { retriever.release() }
        }.getOrDefault(TrackArtwork(null, null, null))
        synchronized(artworkCache) { artworkCache.put(uriString, result) }
        result
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private val _state = MutableStateFlow(MusicState())
    val state: StateFlow<MusicState> = _state.asStateFlow()

    private var player: MediaPlayer? = null
    private var navigationDucked = false
    private var progressJob: Job? = null
    private var folderUri: Uri? = null
    private var scanGeneration = 0

    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var focusRequest: AudioFocusRequest? = null

    private val audioAttributes: AudioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
        .build()

    /**
     * Foco de audio: sólo pausamos ante una pérdida **permanente** (otra app toma
     * el control, una llamada…). Ante una atenuación transitoria no hacemos nada:
     * el sistema baja el volumen y recuperamos solos.
     */
    private val focusChangeListener = AudioManager.OnAudioFocusChangeListener { change ->
        if (change == AudioManager.AUDIOFOCUS_LOSS) pause()
    }

    /** Atenúa solo esta pista mientras habla el copiloto; no cambia el volumen del teléfono. */
    fun setNavigationDucked(ducked: Boolean) {
        if (navigationDucked == ducked) return
        navigationDucked = ducked
        val volume = if (ducked) 0.28f else 1f
        runCatching { player?.setVolume(volume, volume) }
    }

    /** Carpeta elegida (URI SAF en texto). Vacío/`null` = sin música. */
    fun setFolder(uriString: String?) {
        val uri = uriString?.takeIf { it.isNotBlank() }?.let(Uri::parse)
        if (uri == folderUri) return
        scanGeneration++
        folderUri = uri
        stopInternal()
        _state.value = MusicState()
        if (uri == null) {
            prefs.edit().clear().apply()
            _state.value = MusicState()
            return
        }
        scan(uri)
    }

    /** Vuelve a leer la carpeta actual (útil si añades canciones). */
    fun rescan() {
        folderUri?.let { scan(it) }
    }

    private fun scan(uri: Uri) {
        val generation = ++scanGeneration
        _state.value = _state.value.copy(
            isScanning = true,
            error = null,
            folderName = _state.value.folderName,
        )
        scope.launch {
            val (name, tracks) = withContext(Dispatchers.IO) {
                val root = runCatching { DocumentsContract.getTreeDocumentId(uri) }.getOrNull()
                    ?: return@withContext "Música" to emptyList<Track>()
                val label = documentName(uri, root) ?: "Música"
                label to collectTracks(uri, root, label)
            }
            if (generation != scanGeneration || uri != folderUri) return@launch
            val currentUri = _state.value.current?.uri
            val rememberedUri = prefs.getString("track_uri", null)
                ?.takeIf { prefs.getString("folder_uri", null) == uri.toString() }
            val selected = tracks.indexOfFirst { it.uri == currentUri || it.uri == rememberedUri }
                .takeIf { it >= 0 } ?: if (tracks.isEmpty()) -1 else 0
            val keepPlayback = player != null && tracks.getOrNull(selected)?.uri == currentUri
            if (!keepPlayback && player != null) stopInternal()
            _state.value = _state.value.copy(
                folderName = name,
                tracks = tracks,
                isScanning = false,
                currentIndex = selected,
                isPlaying = keepPlayback && _state.value.isPlaying,
                positionMs = if (keepPlayback) _state.value.positionMs else
                    if (tracks.getOrNull(selected)?.uri == rememberedUri) prefs.getLong("position_ms", 0L) else 0L,
                durationMs = if (keepPlayback) _state.value.durationMs else 0L,
                error = if (tracks.isEmpty()) "No se encontraron canciones en esa carpeta." else null,
            )
        }
    }

    // ---- Reproducción --------------------------------------------------------

    fun toggle() {
        if (_state.value.isPlaying) pause() else play(_state.value.currentIndex)
    }

    fun play(index: Int = _state.value.currentIndex) {
        val tracks = _state.value.tracks
        if (tracks.isEmpty()) return
        val i = if (index < 0) 0 else index.coerceIn(0, tracks.lastIndex)
        val track = tracks[i]
        val state = _state.value
        val atEnd = state.durationMs > 0 && state.positionMs >= state.durationMs
        val resumePosition = if (state.current?.uri == track.uri && !atEnd) state.positionMs else 0L
        stopInternal()
        if (!requestAudioFocus()) {
            _state.value = _state.value.copy(error = "Otra app está usando el audio.")
            return
        }
        val mp = MediaPlayer()
        player = mp
        _state.value = _state.value.copy(currentIndex = i, isPlaying = false, positionMs = resumePosition, durationMs = if (state.current?.uri == track.uri) state.durationMs else 0L, error = null)
        runCatching {
            mp.setAudioAttributes(audioAttributes)
            mp.setDataSource(context, Uri.parse(track.uri))
            mp.setOnPreparedListener {
                if (it !== player) return@setOnPreparedListener
                val volume = if (navigationDucked) 0.28f else 1f
                it.setVolume(volume, volume)
                val safePosition = resumePosition.coerceIn(0L, (it.duration.toLong() - 1L).coerceAtLeast(0L))
                if (safePosition > 0L) it.seekTo(safePosition.toInt())
                it.start()
                _state.value = _state.value.copy(
                    currentIndex = i,
                    isPlaying = true,
                    durationMs = it.duration.toLong().coerceAtLeast(0L),
                    positionMs = safePosition,
                    error = null,
                )
                savePosition(track.uri, safePosition)
                startProgress()
                onPlaybackStarted()
            }
            mp.setOnCompletionListener { onTrackFinished() }
            mp.setOnErrorListener { failed, _, _ ->
                if (failed !== player) return@setOnErrorListener true
                stopInternal()
                _state.value = _state.value.copy(isPlaying = false, error = "No se pudo reproducir «${track.title}».")
                true
            }
            mp.prepareAsync()
        }.onFailure {
            stopInternal()
            _state.value = _state.value.copy(isPlaying = false, error = "No se pudo abrir el archivo.")
        }
    }

    fun pause() {
        val position = runCatching {
            player?.takeIf { it.isPlaying }?.run { pause(); currentPosition.toLong() }
        }.getOrNull() ?: _state.value.positionMs
        progressJob?.cancel()
        _state.value = _state.value.copy(isPlaying = false, positionMs = position)
        _state.value.current?.let { savePosition(it.uri, _state.value.positionMs) }
        abandonAudioFocus()
    }

    fun next() = advance(automatic = false)

    fun previous() {
        val s = _state.value
        if (s.tracks.isEmpty()) return
        // «Anterior» siempre va a la pista previa; en la primera reinicia.
        if (s.currentIndex > 0) play(s.currentIndex - 1) else seekTo(0L)
    }

    fun seekTo(ms: Long) {
        val target = ms.coerceIn(0L, _state.value.durationMs.coerceAtLeast(0L))
        runCatching { player?.seekTo(target.toInt()) }
        _state.value = _state.value.copy(positionMs = target)
        _state.value.current?.let { savePosition(it.uri, target) }
    }

    fun toggleShuffle() {
        _state.value = _state.value.copy(shuffle = !_state.value.shuffle)
    }

    fun cycleRepeat() {
        val next = when (_state.value.repeat) {
            RepeatMode.OFF -> RepeatMode.ALL
            RepeatMode.ALL -> RepeatMode.ONE
            RepeatMode.ONE -> RepeatMode.OFF
        }
        _state.value = _state.value.copy(repeat = next)
    }

    /** Al terminar una pista: aplica repetición y avanza sola. */
    private fun onTrackFinished() {
        when (_state.value.repeat) {
            RepeatMode.ONE -> {
                _state.value = _state.value.copy(positionMs = 0L)
                play(_state.value.currentIndex)
            }
            else -> if (!advance(automatic = true)) {
                stopInternal()
                _state.value = _state.value.copy(isPlaying = false, positionMs = _state.value.durationMs)
                _state.value.current?.let { savePosition(it.uri, 0L) }
            }
        }
    }

    /** Avanza de pista; devuelve `false` si la lista terminó (sin repetir). */
    private fun advance(automatic: Boolean): Boolean {
        val s = _state.value
        if (s.tracks.isEmpty()) return false
        val idx = if (s.shuffle && s.tracks.size > 1) {
            var candidate = s.currentIndex
            while (candidate == s.currentIndex) candidate = (0 until s.tracks.size).random()
            candidate
        } else {
            s.currentIndex + 1
        }
        if (idx > s.tracks.lastIndex) {
            if (s.repeat == RepeatMode.ALL) {
                play(0)
                return true
            }
            if (automatic) return false
            play(0)
            return true
        }
        play(idx)
        return true
    }

    private fun startProgress() {
        progressJob?.cancel()
        progressJob = scope.launch {
            var lastSaved = android.os.SystemClock.elapsedRealtime()
            while (isActive) {
                val mp = player ?: break
                if (_state.value.isPlaying) {
                    val pos = runCatching { mp.currentPosition.toLong() }.getOrDefault(0L)
                    _state.value = _state.value.copy(positionMs = pos)
                    val now = android.os.SystemClock.elapsedRealtime()
                    if (now - lastSaved >= 5_000L) {
                        lastSaved = now
                        _state.value.current?.let { savePosition(it.uri, pos) }
                    }
                }
                delay(500)
            }
        }
    }

    private fun stopInternal() {
        progressJob?.cancel()
        progressJob = null
        val mp = player
        player = null
        runCatching {
            mp?.setOnCompletionListener(null)
            mp?.setOnErrorListener(null)
            mp?.setOnPreparedListener(null)
            mp?.reset()
            mp?.release()
        }
        abandonAudioFocus()
    }

    /** Libera el reproductor (al cerrar la app). */
    fun release() {
        _state.value.current?.let { savePosition(it.uri, _state.value.positionMs) }
        stopInternal()
        _state.value = _state.value.copy(isPlaying = false)
    }

    private fun savePosition(trackUri: String, positionMs: Long) {
        prefs.edit()
            .putString("folder_uri", folderUri?.toString())
            .putString("track_uri", trackUri)
            .putLong("position_ms", positionMs.coerceAtLeast(0L))
            .apply()
    }

    // ---- Foco de audio -------------------------------------------------------

    private fun requestAudioFocus(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(audioAttributes)
                .setOnAudioFocusChangeListener(focusChangeListener)
                .build()
            focusRequest = request
            return audioManager.requestAudioFocus(request) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        }
        @Suppress("DEPRECATION")
        val result = audioManager.requestAudioFocus(
            focusChangeListener,
            AudioManager.STREAM_MUSIC,
            AudioManager.AUDIOFOCUS_GAIN,
        )
        return result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
    }

    private fun abandonAudioFocus() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
            focusRequest = null
        } else {
            @Suppress("DEPRECATION")
            audioManager.abandonAudioFocus(focusChangeListener)
        }
    }

    // ---- Exploración de la carpeta (SAF) ------------------------------------

    private fun collectTracks(treeUri: Uri, rootDocId: String, rootName: String): List<Track> {
        val out = mutableListOf<Track>()
        val visited = HashSet<String>()
        walk(treeUri, rootDocId, rootName, 0, visited, out)
        return out.sortedBy { it.title.lowercase() }
    }

    private fun walk(
        treeUri: Uri,
        docId: String,
        folderLabel: String,
        depth: Int,
        visited: MutableSet<String>,
        out: MutableList<Track>,
    ) {
        if (depth > 8 || !visited.add(docId)) return
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, docId)
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
        )
        runCatching {
            context.contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
                while (cursor.moveToNext()) {
                    val id = cursor.getString(0) ?: continue
                    val name = cursor.getString(1) ?: continue
                    val mime = cursor.getString(2).orEmpty()
                    when {
                        mime == DocumentsContract.Document.MIME_TYPE_DIR ->
                            walk(treeUri, id, name, depth + 1, visited, out)

                        isAudio(name, mime) -> {
                            val docUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, id)
                            out += Track(
                                uri = docUri.toString(),
                                title = name.substringBeforeLast('.').trim(),
                                folder = folderLabel,
                            )
                        }
                    }
                }
            }
        }
    }

    private fun documentName(treeUri: Uri, docId: String?): String? {
        if (docId == null) return null
        val docUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)
        return runCatching {
            context.contentResolver.query(
                docUri,
                arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
        }.getOrNull()
    }

    private fun isAudio(name: String, mime: String): Boolean =
        mime.startsWith("audio/") || name.substringAfterLast('.', "").lowercase() in AUDIO_EXTENSIONS

    private companion object {
        val AUDIO_EXTENSIONS = setOf(
            "mp3", "m4a", "m4b", "aac", "ogg", "oga", "opus", "wav", "flac",
            "mp4", "3gp", "mka", "wma", "aiff", "aif", "mid",
        )
    }
}
