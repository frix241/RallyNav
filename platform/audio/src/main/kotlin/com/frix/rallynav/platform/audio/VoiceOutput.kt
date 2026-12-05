package com.frix.rallynav.platform.audio

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.Locale

data class Phrase(
    val text: String,
    val id: String = System.currentTimeMillis().toString(),
    val priority: Int = 0,
)

/** Una voz disponible en algún motor TTS instalado en el dispositivo. */
data class VoiceOption(
    val name: String,
    val localeTag: String,
    val label: String,
    val quality: Int,
    val networkRequired: Boolean,
)

/** Un motor TTS instalado (Google, Samsung, etc.). */
data class TtsEngineOption(
    val packageName: String,
    val label: String,
    val isDefault: Boolean,
)

/**
 * Cómo se relaciona la voz del copiloto con lo que suene en el móvil (música).
 *
 * - [Duck] (por defecto): pide foco **transitorio con atenuación**; la música
 *   baja un poco de volumen mientras se habla, pero **nunca se pausa**.
 * - [Interrupt]: foco transitorio sin atenuación (la música puede bajar más).
 * - [NoFocus]: no pide foco en absoluto; la voz se mezcla por encima de la
 *   música usando el canal de navegación. Cero interferencia.
 */
data class AudioFocusPolicy(
    val requestFocus: Boolean = true,
    val duckOnTransientLoss: Boolean = true,
) {
    companion object {
        val Duck = AudioFocusPolicy(requestFocus = true, duckOnTransientLoss = true)
        val Interrupt = AudioFocusPolicy(requestFocus = true, duckOnTransientLoss = false)
        val NoFocus = AudioFocusPolicy(requestFocus = false, duckOnTransientLoss = false)

        /** Traduce el ajuste persistido (`duck` / `interrupt` / `none`). */
        fun fromSetting(value: String): AudioFocusPolicy = when (value.lowercase()) {
            "none", "nofocus", "off" -> NoFocus
            "interrupt" -> Interrupt
            else -> Duck
        }
    }
}

/**
 * Salida de voz utilizando TextToSpeech. Gestiona foco de audio y estado de habla.
 */
class VoiceOutput(
    private val context: Context,
) : TextToSpeech.OnInitListener {
    private var tts: TextToSpeech? = null
    private var ttsReady = false

    private val _isSpeaking = MutableStateFlow(false)
    val isSpeaking: StateFlow<Boolean> = _isSpeaking.asStateFlow()

    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var focusRequest: AudioFocusRequest? = null

    /**
     * Atributos de audio con *usage* de navegación: el sistema trata la voz del
     * copiloto como guía de navegación y la mezcla con la música en lugar de
     * reemplazarla (evita que el reproductor se detenga).
     */
    private val audioAttributes: AudioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()

    /** Política de foco actual (configurable desde Ajustes). */
    @Volatile
    var focusPolicy: AudioFocusPolicy = AudioFocusPolicy.Duck

    /** Velocidad de habla (1.0 = normal). */
    @Volatile
    private var speechRate: Float = 1.0f

    /** Tono de la voz (1.0 = normal). Permite caracterizar la voz. */
    @Volatile
    private var speechPitch: Float = 1.0f

    /** Nombre de la voz elegida (`null`/vacío = voz por defecto del idioma). */
    @Volatile
    private var selectedVoiceName: String? = null

    /** Paquete del motor TTS elegido (`null` = motor por defecto del sistema). */
    @Volatile
    private var selectedEnginePackage: String? = null

    private val _voices = MutableStateFlow<List<VoiceOption>>(emptyList())

    /** Voces disponibles en el motor actual (se rellena tras inicializar). */
    val voices: StateFlow<List<VoiceOption>> = _voices.asStateFlow()

    private val _engines = MutableStateFlow<List<TtsEngineOption>>(emptyList())

    /** Motores TTS instalados en el dispositivo. */
    val engines: StateFlow<List<TtsEngineOption>> = _engines.asStateFlow()

    /** Cambia la velocidad de habla y la aplica si el motor ya está listo. */
    fun setSpeechRate(rate: Float) {
        speechRate = rate.coerceIn(0.5f, 2.0f)
        if (ttsReady) runCatching { tts?.setSpeechRate(speechRate) }
    }

    /** Cambia el tono de la voz y lo aplica si el motor ya está listo. */
    fun setSpeechPitch(pitch: Float) {
        speechPitch = pitch.coerceIn(0.5f, 2.0f)
        if (ttsReady) runCatching { tts?.setPitch(speechPitch) }
    }

    /** Selecciona una voz por nombre (vacío = voz por defecto del idioma). */
    fun selectVoice(name: String?) {
        selectedVoiceName = name?.takeIf { it.isNotBlank() }
        applySelectedVoice()
    }

    /**
     * Selecciona el motor TTS por paquete. Como el motor no se puede cambiar en
     * caliente, se reinicia el motor de síntesis conservando la configuración.
     */
    fun selectEngine(packageName: String?) {
        val pkg = packageName?.takeIf { it.isNotBlank() }
        if (pkg == selectedEnginePackage) return
        selectedEnginePackage = pkg
        val old = tts
        ttsReady = false
        runCatching { old?.shutdown() }
        tts = if (pkg == null) {
            TextToSpeech(context, this)
        } else {
            TextToSpeech(context, this, pkg)
        }
    }

    private fun applySelectedVoice() {
        val engine = tts ?: return
        if (!ttsReady) return
        val voice = selectedVoiceName?.let { name ->
            runCatching { engine.voices?.firstOrNull { it.name == name } }.getOrNull()
        }
        if (voice != null) {
            runCatching { engine.voice = voice }
        } else {
            runCatching { engine.language = Locale.getDefault() }
        }
    }

    /** Reenumera voces y motores disponibles (tras inicializar o al cambiar de motor). */
    fun refreshVoices() {
        val engine = tts ?: return
        val defaultPkg = runCatching { engine.defaultEngine }.getOrNull()
        _engines.value = runCatching { engine.engines }
            .getOrNull()
            .orEmpty()
            .map { TtsEngineOption(it.name, it.label, it.name == defaultPkg) }
            .sortedBy { it.label.lowercase() }

        val all = runCatching { engine.voices }.getOrNull().orEmpty()
        val mapped = all.map { v ->
            VoiceOption(
                name = v.name,
                localeTag = v.locale?.toLanguageTag().orEmpty(),
                label = friendlyLabel(v),
                quality = v.quality,
                networkRequired = v.isNetworkConnectionRequired,
            )
        }.sortedWith(compareBy({ !it.localeTag.startsWith("es") }, { it.localeTag }, { it.quality }))

        // Evita etiquetas repetidas añadiendo un índice.
        val seen = HashMap<String, Int>()
        _voices.value = mapped.map { opt ->
            val n = (seen[opt.label] ?: 0) + 1
            seen[opt.label] = n
            if (n == 1) opt else opt.copy(label = "${opt.label} (${n})")
        }
    }

    private fun friendlyLabel(v: Voice): String {
        val locale = v.locale
        val base = locale?.displayName?.replaceFirstChar { it.uppercase() } ?: v.name
        val quality = when {
            v.quality >= Voice.QUALITY_VERY_HIGH -> "muy alta"
            v.quality >= Voice.QUALITY_HIGH -> "alta"
            v.quality >= Voice.QUALITY_NORMAL -> "normal"
            else -> "baja"
        }
        val net = if (v.isNetworkConnectionRequired) " · online" else ""
        return "$base · $quality$net"
    }

    private val utteranceQueue = Channel<Phrase>(Channel.UNLIMITED)
    private var currentUtteranceId: String? = null

    init {
        tts = TextToSpeech(context, this)
    }

    override fun onInit(status: Int) {
        if (status == TextToSpeech.SUCCESS) {
            tts?.language = Locale.getDefault()
            // Fija el canal de salida (navegación) para no pisar la música.
            runCatching { tts?.setAudioAttributes(audioAttributes) }
            tts?.setSpeechRate(speechRate)
            runCatching { tts?.setPitch(speechPitch) }
            ttsReady = true
            setupListener()
            refreshVoices()
            applySelectedVoice()
        } else {
            ttsReady = false
        }
    }

    private fun setupListener() {
        tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {
                currentUtteranceId = utteranceId
                _isSpeaking.value = true
            }

            override fun onDone(utteranceId: String?) {
                if (utteranceId == currentUtteranceId) {
                    _isSpeaking.value = false
                    currentUtteranceId = null
                    abandonAudioFocus()
                }
            }

            override fun onError(utteranceId: String?) {
                if (utteranceId == currentUtteranceId) {
                    _isSpeaking.value = false
                    currentUtteranceId = null
                    abandonAudioFocus()
                }
            }

            override fun onStop(utteranceId: String?, interrupted: Boolean) {
                if (utteranceId == currentUtteranceId) {
                    _isSpeaking.value = false
                    currentUtteranceId = null
                    abandonAudioFocus()
                }
            }
        })
    }

    /**
     * Emite una frase. Si priority es alto, puede interrumpir la actual.
     * Si no se pasa [policy], se usa la [focusPolicy] configurada.
     */
    suspend fun emit(phrase: Phrase, policy: AudioFocusPolicy? = null): Boolean {
        if (!ttsReady) return false
        requestAudioFocus(policy ?: focusPolicy)
        val params = HashMap<String, String>()
        params[TextToSpeech.Engine.KEY_PARAM_UTTERANCE_ID] = phrase.id
        tts?.speak(phrase.text, TextToSpeech.QUEUE_ADD, params)
        return true
    }

    /**
     * Emite con prioridad (más alta interrumpe). Implementación simple: si hay habla y prioridad mayor, stop + speak.
     */
    suspend fun emitWithPriority(phrase: Phrase, currentPriority: Int = phrase.priority): Boolean {
        if (!ttsReady) return false
        if (_isSpeaking.value && phrase.priority < currentPriority) {
            // Baja prioridad, no interrumpir por ahora - cola simple
        } else if (_isSpeaking.value && phrase.priority >= currentPriority) {
            stop()
        }
        return emit(phrase)
    }

    fun stop() {
        tts?.stop()
        _isSpeaking.value = false
        abandonAudioFocus()
    }

    /** Habla una frase de prueba (vacía la cola previa) para preescuchar la voz. */
    suspend fun preview(text: String, policy: AudioFocusPolicy? = null): Boolean {
        if (!ttsReady) return false
        stop()
        requestAudioFocus(policy ?: focusPolicy)
        val params = HashMap<String, String>()
        val id = "preview-" + System.currentTimeMillis()
        params[TextToSpeech.Engine.KEY_PARAM_UTTERANCE_ID] = id
        currentUtteranceId = id
        tts?.speak(text, TextToSpeech.QUEUE_FLUSH, params)
        return true
    }

    fun shutdown() {
        tts?.shutdown()
        ttsReady = false
        abandonAudioFocus()
    }

    private fun requestAudioFocus(policy: AudioFocusPolicy) {
        if (!policy.requestFocus) return
        val gain = if (policy.duckOnTransientLoss) {
            AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
        } else {
            AudioManager.AUDIOFOCUS_GAIN_TRANSIENT
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val request = AudioFocusRequest.Builder(gain)
                .setAudioAttributes(audioAttributes)
                .setOnAudioFocusChangeListener { /* opcional */ }
                .build()
            focusRequest = request
            audioManager.requestAudioFocus(request)
        } else {
            @Suppress("DEPRECATION")
            audioManager.requestAudioFocus(
                null,
                AudioManager.STREAM_MUSIC,
                gain
            )
        }
    }

    private fun abandonAudioFocus() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
            focusRequest = null
        } else {
            @Suppress("DEPRECATION")
            audioManager.abandonAudioFocus(null)
        }
    }
}
