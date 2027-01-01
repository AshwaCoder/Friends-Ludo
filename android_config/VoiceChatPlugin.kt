package com.friendsludo.app

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.NoiseSuppressor
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread

/**
 * Zero-dependency native Android live voice plugin using AudioRecord + AudioTrack.
 * Streams 16 kHz 16-bit mono PCM chunks (~20ms / 640 bytes) to Dart for IMA-ADPCM compression.
 */
class VoiceChatPlugin(private val activity: Activity) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        const val METHOD_CHANNEL = "friends_ludo/voice"
        const val EVENT_CHANNEL = "friends_ludo/voice_stream"
        const val REQUEST_AUDIO_PERMISSION = 4109
        private const val SAMPLE_RATE = 16000
        private const val FRAME_BYTES = 640 // 20ms at 16kHz, 16-bit mono
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val playExecutor = Executors.newSingleThreadExecutor()
    private var eventSink: EventChannel.EventSink? = null
    private var pendingPermResult: MethodChannel.Result? = null

    private var audioRecord: AudioRecord? = null
    private var audioTrack: AudioTrack? = null
    private var echoCanceler: AcousticEchoCanceler? = null
    private var noiseSuppressor: NoiseSuppressor? = null
    private val isRecording = AtomicBoolean(false)
    private var recordThread: Thread? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasPermission" -> result.success(hasAudioPermission())
            "requestPermission" -> {
                if (hasAudioPermission()) {
                    result.success(true)
                } else {
                    pendingPermResult = result
                    ActivityCompat.requestPermissions(
                        activity,
                        arrayOf(Manifest.permission.RECORD_AUDIO),
                        REQUEST_AUDIO_PERMISSION
                    )
                }
            }
            "start" -> {
                val speakerOn = call.argument<Boolean>("speakerOn") ?: true
                result.success(startVoice(speakerOn = speakerOn, captureMic = true))
            }
            "startPlaybackOnly" -> {
                val speakerOn = call.argument<Boolean>("speakerOn") ?: true
                result.success(startVoice(speakerOn = speakerOn, captureMic = false))
            }
            "stop" -> {
                stopVoice()
                result.success(null)
            }
            "setSpeaker" -> {
                val on = call.argument<Boolean>("on") ?: true
                setSpeakerphone(on)
                result.success(null)
            }
            "playPcm" -> {
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes != null && bytes.isNotEmpty()) {
                    playExecutor.execute {
                        ensurePlaybackTrack(true)
                        try {
                            audioTrack?.write(bytes, 0, bytes.size)
                        } catch (_: Exception) {}
                    }
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode == REQUEST_AUDIO_PERMISSION) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermResult?.success(granted)
            pendingPermResult = null
            return true
        }
        return false
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private fun hasAudioPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun setSpeakerphone(on: Boolean) {
        try {
            val am = activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            am.mode = AudioManager.MODE_IN_COMMUNICATION
            @Suppress("DEPRECATION")
            am.isSpeakerphoneOn = on
        } catch (_: Exception) {}
    }

    @Synchronized
    private fun ensurePlaybackTrack(speakerOn: Boolean) {
        if (audioTrack != null) return
        setSpeakerphone(speakerOn)
        val minBuf = AudioTrack.getMinBufferSize(
            SAMPLE_RATE,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        ).coerceAtLeast(FRAME_BYTES * 4)

        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()

        val format = AudioFormat.Builder()
            .setSampleRate(SAMPLE_RATE)
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .build()

        audioTrack = AudioTrack.Builder()
            .setAudioAttributes(attrs)
            .setAudioFormat(format)
            .setBufferSizeInBytes(minBuf)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()
        audioTrack?.play()
    }

    private fun startVoice(speakerOn: Boolean, captureMic: Boolean): Boolean {
        return try {
            ensurePlaybackTrack(speakerOn)
            if (captureMic && hasAudioPermission() && !isRecording.get()) {
                val minBuf = AudioRecord.getMinBufferSize(
                    SAMPLE_RATE,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT
                ).coerceAtLeast(FRAME_BYTES * 4)

                val recorder = AudioRecord(
                    MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                    SAMPLE_RATE,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    minBuf
                )
                audioRecord = recorder

                try {
                    if (AcousticEchoCanceler.isAvailable()) {
                        echoCanceler = AcousticEchoCanceler.create(recorder.audioSessionId)?.apply {
                            enabled = true
                        }
                    }
                    if (NoiseSuppressor.isAvailable()) {
                        noiseSuppressor = NoiseSuppressor.create(recorder.audioSessionId)?.apply {
                            enabled = true
                        }
                    }
                } catch (_: Exception) {}

                recorder.startRecording()
                isRecording.set(true)
                recordThread = thread(start = true, name = "LudoVoiceCapture") {
                    val buf = ByteArray(FRAME_BYTES)
                    while (isRecording.get()) {
                        val read = recorder.read(buf, 0, buf.size)
                        if (read > 0) {
                            val copy = buf.copyOf(read)
                            mainHandler.post {
                                eventSink?.success(copy)
                            }
                        }
                    }
                }
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    @Synchronized
    fun stopVoice() {
        isRecording.set(false)
        try {
            recordThread?.join(250)
        } catch (_: Exception) {}
        recordThread = null

        try {
            echoCanceler?.release()
        } catch (_: Exception) {}
        echoCanceler = null

        try {
            noiseSuppressor?.release()
        } catch (_: Exception) {}
        noiseSuppressor = null

        try {
            audioRecord?.stop()
            audioRecord?.release()
        } catch (_: Exception) {}
        audioRecord = null

        try {
            audioTrack?.stop()
            audioTrack?.release()
        } catch (_: Exception) {}
        audioTrack = null
    }
}
