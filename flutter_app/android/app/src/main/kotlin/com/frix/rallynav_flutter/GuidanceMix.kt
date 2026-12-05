package com.frix.rallynav_flutter

import android.content.Context
import android.media.AudioAttributes
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import com.frix.rallynav.platform.audio.MusicPlayer

/** Audio attenuation follows actual TTS callbacks, including a phrase replaced mid-sentence. */
internal object GuidanceMix {
    private val main = Handler(Looper.getMainLooper())
    private var token = 0L
    private var duck = true
    private var current: String? = null
    private var music: MusicPlayer? = null

    fun attach(context: Context, voice: TextToSpeech) {
        music = LocalMusic.player(context)
        voice.setAudioAttributes(AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
        voice.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String?) { main.post { if (id == current) music?.setNavigationDucked(duck) } }
            override fun onDone(id: String?) = finish(id)
            @Deprecated("Android callback")
            override fun onError(id: String?) = finish(id)
            override fun onStop(id: String?, interrupted: Boolean) = finish(id)
        })
    }
    private fun finish(id: String?) {
        main.post {
            if (id == current) {
                current = null
                music?.setNavigationDucked(false)
            }
        }
    }
    fun speak(voice: TextToSpeech, instruction: String, attenuate: Boolean) {
        duck = attenuate
        if (!duck) music?.setNavigationDucked(false)
        val id = "guidance-" + ++token
        current = id
        if (voice.speak(instruction, TextToSpeech.QUEUE_FLUSH, null, id) == TextToSpeech.ERROR) finish(id)
    }
    fun stop(voice: TextToSpeech?) {
        current = null
        voice?.stop()
        music?.setNavigationDucked(false)
    }
}
