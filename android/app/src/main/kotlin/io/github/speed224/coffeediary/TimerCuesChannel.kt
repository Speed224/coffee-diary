package io.github.speed224.coffeediary

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Platform side of `coffee_diary/timer_cues` (ADR-0034): alarm-usage vibration and a
 * notification-stream SoundPool, independent of the system touch settings.
 */
class TimerCuesChannel(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "coffee_diary/timer_cues")
    private var pool: SoundPool? = null
    private val soundIds = HashMap<String, Int>()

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
                "prepare" -> prepare()
                "play" -> play(
                    call.argument<String>("cue") ?: "edge",
                    call.argument<Boolean>("vibrate") ?: false,
                    call.argument<Boolean>("sound") ?: false,
                )
                "release" -> release()
                else -> return result.notImplemented()
            }
            result.success(null)
        } catch (e: Exception) {
            // Best effort: the timer works without cues.
            result.error("cue_failed", e.message, null)
        }
    }

    private fun prepare() {
        if (pool != null) return
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val sp = SoundPool.Builder().setMaxStreams(2).setAudioAttributes(attrs).build()
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            for (cue in listOf("edge", "mark")) {
                val key = loader.getLookupKeyForAsset("assets/sounds/timer_$cue.wav")
                context.assets.openFd(key).use { soundIds[cue] = sp.load(it, 1) }
            }
        } catch (e: Exception) {
            sp.release()
            soundIds.clear()
            throw e
        }
        pool = sp
    }

    private fun release() {
        pool?.release()
        pool = null
        soundIds.clear()
    }

    private fun play(cue: String, vibrate: Boolean, sound: Boolean) {
        val edge = cue == "edge"
        if (vibrate) vibrate(if (edge) 60L else 30L, if (edge) 255 else 180)
        if (sound) {
            val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            if (audio.ringerMode == AudioManager.RINGER_MODE_NORMAL) {
                prepare()
                soundIds[cue]?.let { pool?.play(it, 1f, 1f, 1, 0, 1f) }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun vibrate(millis: Long, amplitude: Int) {
        val vibrator: Vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager)
                .defaultVibrator
        } else {
            context.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        if (!vibrator.hasVibrator()) return
        val effect = VibrationEffect.createOneShot(
            millis,
            if (vibrator.hasAmplitudeControl()) amplitude else VibrationEffect.DEFAULT_AMPLITUDE,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            vibrator.vibrate(
                effect,
                VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM),
            )
        } else {
            vibrator.vibrate(
                effect,
                AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build(),
            )
        }
    }
}
