package mu.lokal360.lokal360_pos

import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var tone: ToneGenerator? = null
    private val handler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lokal360/beep")
            .setMethodCallHandler { call, result ->
                if (call.method != "beep") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val generator = generator()
                    generator.startTone(ToneGenerator.TONE_PROP_BEEP, 160)
                    handler.postDelayed({
                        generator.startTone(ToneGenerator.TONE_PROP_BEEP, 180)
                    }, 220)
                    result.success(null)
                } catch (error: Exception) {
                    tone?.release()
                    tone = null
                    result.error("beep", error.message, null)
                }
            }
    }

    private fun generator(): ToneGenerator {
        val current = tone
        if (current != null) return current
        val created = ToneGenerator(stream(), 100)
        tone = created
        return created
    }

    private fun stream(): Int {
        val audio = getSystemService(AUDIO_SERVICE) as AudioManager
        return if (audio.getStreamVolume(AudioManager.STREAM_ALARM) > 0) {
            AudioManager.STREAM_ALARM
        } else {
            AudioManager.STREAM_MUSIC
        }
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        tone?.release()
        tone = null
        super.onDestroy()
    }
}
