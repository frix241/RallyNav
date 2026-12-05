package com.frix.rallynav.platform.audio

import android.speech.tts.UtteranceProgressListener
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

data class UtteranceState(
    val utteranceId: String? = null,
    val isSpeaking: Boolean = false,
    val startedAt: Long = 0L,
)

/**
 * Coordinador de progreso de utterances TTS. Centraliza manejo de eventos.
 */
class UtteranceCoordinator {
    private val _state = MutableStateFlow(UtteranceState())
    val state: StateFlow<UtteranceState> = _state.asStateFlow()

    fun createListener(onStart: (String?) -> Unit = {}, onDone: (String?) -> Unit = {}): UtteranceProgressListener {
        return object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {
                _state.value = UtteranceState(
                    utteranceId = utteranceId,
                    isSpeaking = true,
                    startedAt = System.currentTimeMillis(),
                )
                onStart(utteranceId)
            }

            override fun onDone(utteranceId: String?) {
                if (utteranceId == _state.value.utteranceId) {
                    _state.value = UtteranceState(isSpeaking = false)
                }
                onDone(utteranceId)
            }

            override fun onError(utteranceId: String?) {
                if (utteranceId == _state.value.utteranceId) {
                    _state.value = UtteranceState(isSpeaking = false)
                }
            }

            override fun onStop(utteranceId: String?, interrupted: Boolean) {
                if (utteranceId == _state.value.utteranceId) {
                    _state.value = UtteranceState(isSpeaking = false)
                }
            }
        }
    }

    fun reset() {
        _state.value = UtteranceState()
    }
}
