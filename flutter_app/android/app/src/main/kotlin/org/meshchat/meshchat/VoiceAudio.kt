package org.meshchat.meshchat

import android.Manifest
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Foreground-only voice notes; all plaintext lives in disposable private cache. */
class VoiceAudio(private val activity: MainActivity) {
    private var recorder: MediaRecorder? = null
    private var recordingFile: File? = null
    private var player: MediaPlayer? = null
    private var playbackFile: File? = null
    private var playbackId: String? = null
    private var pendingPermission: MethodChannel.Result? = null

    fun handle(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "start" -> {
                    if (recorder != null || pendingPermission != null) {
                        result.error("BUSY", "A recording is already active.", null)
                    } else if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                        pendingPermission = result
                        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 405)
                    } else start(result)
                }
                "stop" -> {
                    val active = recorder ?: throw IllegalStateException("No recording is active.")
                    active.stop()
                    active.release()
                    recorder = null
                    val file = recordingFile ?: throw IllegalStateException("Recording unavailable.")
                    try {
                        val bytes = file.readBytes()
                        require(bytes.isNotEmpty()) { "Recording was empty. Please try again." }
                        result.success(bytes)
                    } finally { file.delete(); recordingFile = null }
                }
                "cancel" -> { cancelRecording(); result.success(null) }
                "play" -> {
                    stopPlayback()
                    val bytes = call.argument<ByteArray>("bytes") ?: throw IllegalArgumentException("Missing audio.")
                    require(bytes.size in 1..10485760)
                    val file = File.createTempFile("voice-play-", ".m4a", activity.cacheDir)
                    playbackFile = file
                    file.writeBytes(bytes)
                    val next = MediaPlayer()
                    player = next
                    next.setAudioAttributes(AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
                    next.setDataSource(file.path)
                    next.setOnCompletionListener { if (player === it) stopPlayback() }
                    next.setOnErrorListener { _, _, _ -> stopPlayback(); true }
                    next.prepare()
                    playbackId = call.argument<String>("id")
                    next.start()
                    result.success(next.duration)
                }
                "position" -> result.success(mapOf(
                    "playing" to (playbackId == call.argument<String>("id") && player?.isPlaying == true),
                    "position" to if (playbackId == call.argument<String>("id")) (player?.currentPosition ?: 0) else 0
                ))
                "stopPlayback" -> {
                    if (call.argument<String>("id") == playbackId) stopPlayback()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            if (call.method == "start" || call.method == "stop") cancelRecording()
            if (call.method == "play") stopPlayback()
            result.error("AUDIO", e.message ?: "Audio unavailable. Please retry.", null)
        }
    }

    @Suppress("DEPRECATION")
    private fun start(result: MethodChannel.Result) {
        stopPlayback()
        val file = File.createTempFile("voice-record-", ".m4a", activity.cacheDir)
        recordingFile = file
        val next = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(activity) else MediaRecorder()
        recorder = next
        next.setAudioSource(MediaRecorder.AudioSource.MIC)
        next.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
        next.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
        next.setAudioSamplingRate(44100)
        next.setAudioEncodingBitRate(64000)
        next.setMaxDuration(65000)
        next.setOutputFile(file.path)
        next.prepare()
        next.start()
        result.success(null)
    }

    fun permissionResult(grants: IntArray) {
        val result = pendingPermission ?: return
        pendingPermission = null
        if (grants.isNotEmpty() && grants[0] == PackageManager.PERMISSION_GRANTED) {
            try { start(result) } catch (e: Exception) {
                cancelRecording()
                result.error("AUDIO", "Could not start recording. Check microphone access and retry.", null)
            }
        } else result.error("PERMISSION", "Microphone access is needed for voice messages. You can enable it in Android app settings.", null)
    }

    private fun cancelRecording() {
        pendingPermission?.error("CANCELLED", "Recording cancelled.", null)
        pendingPermission = null
        try { recorder?.release() } catch (_: Exception) {}
        recorder = null
        recordingFile?.delete()
        recordingFile = null
    }

    private fun stopPlayback() {
        try { player?.release() } catch (_: Exception) {}
        player = null
        playbackId = null
        playbackFile?.delete()
        playbackFile = null
    }

    fun release() { cancelRecording(); stopPlayback() }
}
