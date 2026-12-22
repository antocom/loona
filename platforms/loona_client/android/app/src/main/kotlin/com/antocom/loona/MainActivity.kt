package com.antocom.loona

import android.app.UiModeManager
import android.content.Context
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.Bundle
import android.os.Build
import android.media.MediaCodecList
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private fun isTelevision(): Boolean {
        val manager = getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
        return manager.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION ||
            packageManager.hasSystemFeature("android.software.leanback")
    }

    private fun playbackCodecs(): Map<String, String> {
        val videoTypes = mapOf(
            "video/avc" to "h264", "video/hevc" to "hevc",
            "video/x-vnd.on2.vp9" to "vp9", "video/av01" to "av1"
        )
        val audioTypes = mapOf(
            "audio/mp4a-latm" to "aac", "audio/ac3" to "ac3",
            "audio/eac3" to "eac3", "audio/mpeg" to "mp3",
            "audio/flac" to "flac", "audio/opus" to "opus"
        )
        val video = linkedSetOf<String>()
        val audio = linkedSetOf<String>()
        try {
            for (codec in MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos) {
                if (codec.isEncoder) continue
                val hardware = if (Build.VERSION.SDK_INT >= 29) codec.isHardwareAccelerated
                    else !codec.name.contains("google", ignoreCase = true) &&
                         !codec.name.contains("android", ignoreCase = true) &&
                         !codec.name.contains("ffmpeg", ignoreCase = true)
                for (type in codec.supportedTypes) {
                    if (hardware) videoTypes[type.lowercase()]?.let { video.add(it) }
                    audioTypes[type.lowercase()]?.let { audio.add(it) }
                }
            }
        } catch (_: Exception) { }
        return mapOf(
            "video" to video.ifEmpty { setOf("h264") }.joinToString(","),
            "audio" to audio.ifEmpty { setOf("aac") }.joinToString(",")
        )
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        if (isTelevision()) requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.antocom.loona/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isTelevision" -> result.success(isTelevision())
                    "playbackCodecs" -> result.success(playbackCodecs())
                    else -> result.notImplemented()
                }
            }
    }
}
