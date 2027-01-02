package com.friendsludo.app

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.NoiseSuppressor
import android.os.Build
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
 *
 * Includes:
 * - AudioSource fallback (VOICE_COMMUNICATION -> MIC) for broad OEM device compatibility
 * - Explicit AudioRecord.STATE_INITIALIZED and read() error checking
 * - Android 12+ (API 31+) setCommunicationDevice speakerphone routing
 * - Safe audio mode cleanup on stop()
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
    @Volatile private var eventSink: EventChannel.EventSink? = null
    private var pendingPermResult: MethodChannel.Result? = null

    private var audioRecord: AudioRecord? = null
    private var audioTrack: AudioTrack? = null
    private var echoCanceler: AcousticEchoCanceler? = null
    private var noiseSuppressor: NoiseSuppressor? = null
    private val isRecording = AtomicBoolean(false)
    private var recordThread: Thread? = null
    @Volatile private var lastSpeakerOn: Boolean = true

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasPermission" -> result.success(hasAudioPermission())
            "requestPermission" -> {
                if (hasAudioPermission()) {
                    result.success(true)
                } else if (pendingPermResult != null) {
                    // Permission dialog already showing — return false cleanly to avoid hanging.
                    result.success(false)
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
                lastSpeakerOn = speakerOn
                result.success(startVoice(speakerOn = speakerOn, captureMic = true))
            }
            "startPlaybackOnly" -> {
                val speakerOn = call.argument<Boolean>("speakerOn") ?: true
                lastSpeakerOn = speakerOn
                result.success(startVoice(speakerOn = speakerOn, captureMic = false))
            }
            "stop" -> {
                stopVoice()
                result.success(null)
            }
            "setSpeaker" -> {
                val on = call.argument<Boolean>("on") ?: true
                lastSpeakerOn = on
                setSpeakerphone(on)
                result.success(null)
            }
            "playPcm" -> {
                val bytes = call.argument<ByteArray>("bytes")
                val speakerOn = call.argument<Boolean>("speakerOn") ?: lastSpeakerOn
                if (bytes != null && bytes.isNotEmpty()) {
                    playExecutor.execute {
                        ensurePlaybackTrack(speakerOn)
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
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (on) {
                    val speaker = am.availableCommunicationDevices.firstOrNull {
                        it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
                    }
                    if (speaker != null) {
                        am.setCommunicationDevice(speaker)
                    } else {
                        @Suppress("DEPRECATION")
                        am.isSpeakerphoneOn = true
                    }
                } else {
                    val earpiece = am.availableCommunicationDevices.firstOrNull {
                        it.type == AudioDeviceInfo.TYPE_BUILTIN_EARPIECE
                    }
                    if (earpiece != null) {
                        am.setCommunicationDevice(earpiece)
                    } else {
                        am.clearCommunicationDevice()
                    }
                }
            } else {
                @Suppress("DEPRECATION")
                am.isSpeakerphoneOn = on
            }
        } catch (_: Exception) {}
    }

    @Synchronized
    private fun ensurePlaybackTrack(speakerOn: Boolean) {
        if (audioTrack != null && audioTrack?.state == AudioTrack.STATE_INITIALIZED) return
        try {
            audioTrack?.release()
        } catch (_: Exception) {}
        audioTrack = null

        setSpeakerphone(speakerOn)
        val minBuf = AudioTrack.getMinBufferSize(
            SAMPLE_RATE,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        ).coerceAtLeast(FRAME_BYTES * 6)

        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()

        val format = AudioFormat.Builder()
            .setSampleRate(SAMPLE_RATE)
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .build()

        val track = AudioTrack.Builder()
            .setAudioAttributes(attrs)
            .setAudioFormat(format)
            .setBufferSizeInBytes(minBuf)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()
        if (track.state == AudioTrack.STATE_INITIALIZED) {
            track.play()
            audioTrack = track
        } else {
            track.release()
        }
    }

    private fun createInitializedRecorder(minBuf: Int): AudioRecord? {
        val sources = intArrayOf(
            MediaRecorder.AudioSource.VOICE_COMMUNICATION,
            MediaRecorder.AudioSource.MIC
        )
        for (source in sources) {
            try {
                val candidate = AudioRecord(
                    source,
                    SAMPLE_RATE,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    minBuf
                )
                if (candidate.state == AudioRecord.STATE_INITIALIZED) {
                    return candidate
                }
                candidate.release()
            } catch (_: Exception) {}
        }
        return null
    }

    @Synchronized
    private fun startVoice(speakerOn: Boolean, captureMic: Boolean): Boolean {
        return try {
            ensurePlaybackTrack(speakerOn)
            if (!captureMic) return audioTrack != null
            if (!hasAudioPermission()) return false
            if (isRecording.get() && audioRecord != null) return true

            val rawMin = AudioRecord.getMinBufferSize(
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            )
            if (rawMin <= 0) return false
            val minBuf = rawMin.coerceAtLeast(FRAME_BYTES * 6)

            val recorder = createInitializedRecorder(minBuf) ?: return false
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
            if (recorder.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
                try { recorder.release() } catch (_: Exception) {}
                audioRecord = null
                return false
            }

            isRecording.set(true)
            recordThread = thread(start = true, name = "LudoVoiceCapture") {
                val buf = ByteArray(FRAME_BYTES)
                while (isRecording.get()) {
                    val read = try {
                        recorder.read(buf, 0, buf.size)
                    } catch (_: Exception) {
                        -1
                    }
                    if (read > 0) {
                        val evenLen = read and 0x7FFFFFFE // Ensure 16-bit sample alignment
                        if (evenLen > 0) {
                            val copy = buf.copyOf(evenLen)
                            mainHandler.post {
                                eventSink?.success(copy)
                            }
                        }
                    } else if (read == AudioRecord.ERROR_DEAD_OBJECT ||
                        read == AudioRecord.ERROR_INVALID_OPERATION
                    ) {
                        mainHandler.post {
                            eventSink?.error("mic_error", "Microphone stopped responding", read)
                        }
                        isRecording.set(false)
                        break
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
        } catch (_: Exception) {}
        try {
            audioRecord?.release()
        } catch (_: Exception) {}
        audioRecord = null

        try {
            audioTrack?.stop()
        } catch (_: Exception) {}
        try {
            audioTrack?.release()
        } catch (_: Exception) {}
        audioTrack = null

        try {
            val am = activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                am.clearCommunicationDevice()
            } else {
                @Suppress("DEPRECATION")
                am.isSpeakerphoneOn = false
            }
            am.mode = AudioManager.MODE_NORMAL
        } catch (_: Exception) {}
    }
}
