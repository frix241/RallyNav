package com.frix.rallynav_flutter

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.IBinder
import android.os.SystemClock
import com.frix.rallynav.platform.audio.MusicState
import com.frix.rallynav.platform.audio.TrackArtwork
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch

/** Sesión multimedia y notificación del reproductor local. */
class LocalPlaybackService : Service() {

    companion object {

        private const val CHANNEL_ID = "rallynav_music"
        private const val NOTIFICATION_ID = 2002
        private const val ACTION_PREVIOUS = "com.frix.rallynav.music.PREVIOUS"
        private const val ACTION_TOGGLE = "com.frix.rallynav.music.TOGGLE"
        private const val ACTION_NEXT = "com.frix.rallynav.music.NEXT"
        private const val ACTION_STOP = "com.frix.rallynav.music.STOP"
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val player get() = LocalMusic.player(this)
    private lateinit var session: MediaSession
    private lateinit var notifications: NotificationManager
    private var stateJob: Job? = null
    private var foreground = false
    private var lastNotificationKey: Pair<String?, Boolean>? = null
    private var metadataKey: Triple<String?, Long, TrackArtwork?>? = null
    private var lastPublished: MusicState? = null
    private var lastPublishedTime = 0L
    private var artworkUri: String? = null
    private var artwork: TrackArtwork? = null
    private var artworkJob: Job? = null

    override fun onCreate() {
        super.onCreate()
        notifications = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) notifications.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "Reproductor de música", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Controles de reproducción de RallyNav"
                setShowBadge(false)
            },
        )
        session = MediaSession(this, "RallyNavMusic").apply {
            setFlags(MediaSession.FLAG_HANDLES_MEDIA_BUTTONS or MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS)
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() { if (!player.state.value.isPlaying) player.toggle() }
                override fun onPause() { if (player.state.value.isPlaying) player.pause() }
                override fun onSkipToNext() { player.next() }
                override fun onSkipToPrevious() { player.previous() }
                override fun onSeekTo(pos: Long) { player.seekTo(pos) }
                override fun onStop() { stopPlayback() }
            })
            setSessionActivity(openAppIntent())
            isActive = true
        }
        stateJob = scope.launch {
            player.state.collectLatest { state ->
                publishState(state)
            }
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_PREVIOUS -> player.previous()
            ACTION_TOGGLE -> player.toggle()
            ACTION_NEXT -> player.next()
            ACTION_STOP -> {
                stopPlayback()
                return START_NOT_STICKY
            }
        }
        val state = player.state.value
        if (!foreground) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    buildNotification(state),
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
                )
            } else {
                startForeground(NOTIFICATION_ID, buildNotification(state))
            }
            foreground = true
        }
        publishState(state)
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun publishState(state: MusicState) {
        val uri = state.current?.uri
        if (uri == null && foreground) { stopPlayback(); return }
        if (uri != artworkUri) {
            artworkUri = uri
            artwork = null
            artworkJob?.cancel()
            if (uri != null) artworkJob = scope.launch {
                artwork = player.artwork(uri)
                lastNotificationKey = null
                publishState(player.state.value)
            }
        }
        val key = Triple(uri, state.durationMs, artwork)
        if (key != metadataKey) {
            metadataKey = key
            val metadata = MediaMetadata.Builder()
                    .putString(MediaMetadata.METADATA_KEY_TITLE, state.current?.title ?: "RallyNav")
                    .putString(MediaMetadata.METADATA_KEY_ARTIST, artwork?.artist ?: state.current?.folder ?: "Música local")
                    .putString(MediaMetadata.METADATA_KEY_ALBUM, artwork?.album ?: "")
                    .putLong(MediaMetadata.METADATA_KEY_DURATION, state.durationMs)
            artwork?.bitmap?.let { metadata.putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, it) }
            session.setMetadata(metadata.build())
        }
        // Android extrapolates progress using the published position and elapsed time.
        val previous = lastPublished
        val now = SystemClock.elapsedRealtime()
        val predicted = previous?.positionMs?.plus(if (previous.isPlaying) now - lastPublishedTime else 0)
        val changed = previous?.current?.uri != uri || previous?.isPlaying != state.isPlaying ||
            state.durationMs != previous?.durationMs || predicted == null ||
            kotlin.math.abs(state.positionMs - predicted) > 1000
        if (changed) {
            lastPublished = state
            lastPublishedTime = now
            val playbackState = if (state.isPlaying) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED
            session.setPlaybackState(
                PlaybackState.Builder()
                    .setActions(
                        PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or
                            PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_SKIP_TO_NEXT or
                            PlaybackState.ACTION_SKIP_TO_PREVIOUS or PlaybackState.ACTION_SEEK_TO or
                            PlaybackState.ACTION_STOP,
                    )
                    .setState(playbackState, state.positionMs, if (state.isPlaying) 1f else 0f, SystemClock.elapsedRealtime())
                    .build(),
            )
        }
        val notifyKey = state.current?.uri to state.isPlaying
        if (foreground && notifyKey != lastNotificationKey) {
            notifications.notify(NOTIFICATION_ID, buildNotification(state))
            lastNotificationKey = notifyKey
        }
    }

    private fun buildNotification(state: MusicState): Notification {
        val toggleIcon = if (state.isPlaying) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL_ID) else Notification.Builder(this)
        return builder
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle(state.current?.title ?: "RallyNav")
            .setContentText(artwork?.artist ?: state.current?.folder ?: "Música local")
            .setLargeIcon(artwork?.bitmap)
            .setContentIntent(openAppIntent())
            .setCategory(Notification.CATEGORY_TRANSPORT)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOnlyAlertOnce(true)
            .setOngoing(state.isPlaying)
            .addAction(android.R.drawable.ic_media_previous, "Anterior", serviceIntent(ACTION_PREVIOUS, 1))
            .addAction(toggleIcon, if (state.isPlaying) "Pausar" else "Reproducir", serviceIntent(ACTION_TOGGLE, 2))
            .addAction(android.R.drawable.ic_media_next, "Siguiente", serviceIntent(ACTION_NEXT, 3))
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Cerrar", serviceIntent(ACTION_STOP, 4))
            .setStyle(Notification.MediaStyle().setMediaSession(session.sessionToken).setShowActionsInCompactView(0, 1, 2))
            .build()
    }

    private fun serviceIntent(action: String, requestCode: Int): PendingIntent =
        PendingIntent.getService(
            this,
            requestCode,
            Intent(this, LocalPlaybackService::class.java).setAction(action),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun openAppIntent(): PendingIntent = PendingIntent.getActivity(
        this,
        0,
        Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun stopPlayback() {
        player.release()
        if (foreground) stopForeground(STOP_FOREGROUND_REMOVE)
        foreground = false
        stopSelf()
    }

    override fun onDestroy() {
        stateJob?.cancel()
        if (player.state.value.isPlaying) player.pause()
        session.isActive = false
        session.release()
        scope.cancel()
        super.onDestroy()
    }
}
