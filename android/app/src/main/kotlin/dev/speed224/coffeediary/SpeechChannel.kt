package dev.speed224.coffeediary

import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Platform side of `coffee_diary/speech` (ADR-0056): the voice coach over the phone's own
 * [TextToSpeech], with offline voices only. Audio follows the media volume and ducks other
 * audio while it speaks.
 */
class SpeechChannel(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "coffee_diary/speech")
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()
    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
        .setAudioAttributes(attributes)
        .build()

    private var tts: TextToSpeech? = null
    private var initialized = false
    private val waiting = ArrayList<(Boolean) -> Unit>()
    private var utterance = 0

    init {
        channel.setMethodCallHandler(::onCall)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        release()
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "prepare" -> prepare(call.argument<String>("language") ?: "en", result)
                "speak" -> {
                    speak(call.argument<String>("text") ?: "")
                    result.success(null)
                }
                "stop" -> {
                    stop()
                    result.success(null)
                }
                "release" -> {
                    release()
                    result.success(null)
                }
                "openSettings" -> result.success(openSettings())
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            // Best effort: the timer works without the voice.
            result.error("speech_failed", e.message, null)
        }
    }

    /** Creates the engine once (its init is asynchronous), then picks a voice for [language]. */
    private fun prepare(language: String, result: MethodChannel.Result) {
        if (initialized) return result.success(selectVoice(language))
        waiting.add { ok -> result.success(if (ok) selectVoice(language) else "unavailable") }
        if (tts != null) return // Init in flight: answered with the others.
        // The callback gets the engine it was made for: a late one after release() plus a new
        // prepare() must not touch the new engine. Android reports init asynchronously.
        val created = arrayOfNulls<TextToSpeech>(1)
        try {
            created[0] = TextToSpeech(context) { status -> onInit(created[0], status) }
        } catch (e: Exception) {
            // Never leave the lambda queued: the caller answers `result` with the error.
            waiting.removeAt(waiting.lastIndex)
            throw e
        }
        tts = created[0]
    }

    private fun onInit(engine: TextToSpeech?, status: Int) {
        if (engine == null || tts !== engine) {
            engine?.shutdown() // Released meanwhile: release() already answered the waiting ones.
            return
        }
        var ok = status == TextToSpeech.SUCCESS
        if (ok) {
            try {
                engine.setAudioAttributes(attributes)
                engine.setOnUtteranceProgressListener(listener)
                initialized = true
            } catch (e: Exception) {
                ok = false
            }
        }
        if (!ok) {
            engine.shutdown()
            tts = null
        }
        val pending = ArrayList(waiting)
        waiting.clear()
        pending.forEach { it(ok) }
    }

    /** An offline, installed voice of [language]: the engine's default if it qualifies, else the best. */
    private fun selectVoice(language: String): String = try {
        pickVoice(language)
    } catch (e: Exception) {
        "unavailable"
    }

    private fun pickVoice(language: String): String {
        val engine = tts ?: return "unavailable"
        val voices = engine.voices ?: return "unavailable"
        val fits = voices.filter {
            it.locale.language == language &&
                !it.isNetworkConnectionRequired &&
                it.features?.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED) != true
        }
        val default: Voice? = engine.defaultVoice
        val chosen = fits.firstOrNull { it.name == default?.name }
            ?: fits.sortedWith(compareByDescending<Voice> { it.quality }.thenBy { it.latency })
                .firstOrNull()
            ?: return "noVoice"
        return if (engine.setVoice(chosen) == TextToSpeech.SUCCESS) "ready" else "noVoice"
    }

    private fun speak(text: String) {
        val engine = tts ?: return
        if (!initialized || text.isEmpty()) return
        audio.requestAudioFocus(focus)
        utterance++
        // QUEUE_FLUSH: anything still queued is dropped.
        engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "step-$utterance")
    }

    private fun stop() {
        tts?.stop()
        audio.abandonAudioFocusRequest(focus)
    }

    private fun release() {
        tts?.stop()
        tts?.shutdown()
        tts = null
        initialized = false
        val pending = ArrayList(waiting)
        waiting.clear()
        pending.forEach { it(false) }
        audio.abandonAudioFocusRequest(focus)
    }

    private val listener = object : UtteranceProgressListener() {
        override fun onStart(utteranceId: String?) {}

        override fun onDone(utteranceId: String?) = done(utteranceId)

        @Deprecated("Deprecated in Java")
        override fun onError(utteranceId: String?) = done(utteranceId)

        override fun onStop(utteranceId: String?, interrupted: Boolean) = done(utteranceId)
    }

    // A flushed utterance reports onStop after the next one asked for focus: only the latest
    // one gives it back.
    private fun done(utteranceId: String?) {
        if (utteranceId == "step-$utterance") audio.abandonAudioFocusRequest(focus)
    }

    /** The system text-to-speech settings (to install a voice); false when there are none. */
    private fun openSettings(): Boolean {
        for (action in listOf("com.android.settings.TTS_SETTINGS", TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA)) {
            try {
                context.startActivity(Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (e: Exception) {
                // Try the next one.
            }
        }
        return false
    }
}
