package com.antocom.loona

import android.app.UiModeManager
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.content.res.Configuration
import android.net.Uri
import android.os.Bundle
import android.os.Build
import android.media.MediaCodecList
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File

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

    @Suppress("DEPRECATION")
    private fun signatureDigests(packageInfo: android.content.pm.PackageInfo): Set<String> {
        val signatures: Array<Signature>? = packageInfo.signatures
        if (signatures == null || signatures.isEmpty()) return emptySet()
        val digest = java.security.MessageDigest.getInstance("SHA-256")
        return signatures.map { sig ->
            digest.digest(sig.toByteArray()).joinToString("") { "%02x".format(it) }
        }.toSet()
    }

    @Suppress("DEPRECATION")
    private fun apkMatchesCurrentSignature(path: String): Boolean {
        return try {
            val archive = packageManager.getPackageArchiveInfo(path, PackageManager.GET_SIGNATURES)
                ?: return false
            val installed = packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
            val next = signatureDigests(archive)
            next.isNotEmpty() && next == signatureDigests(installed)
        } catch (_: Exception) {
            true
        }
    }

    private fun installApk(path: String, requestPermission: Boolean): String {
        if (!apkMatchesCurrentSignature(path)) return "signature_mismatch"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            if (requestPermission) {
                try {
                    startActivity(
                        Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    )
                    return "permission"
                } catch (_: Exception) {
                    // Some TV systems have no per-app screen; try the installer directly.
                }
            } else {
                return "permission"
            }
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", File(path))
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(intent)
        return "started"
    }

    @Suppress("DEPRECATION")
    override fun onCreate(savedInstanceState: Bundle?) {
        val tv = isTelevision()
        if (tv) requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE
        super.onCreate(savedInstanceState)
        if (!tv) {
            // Draw behind the status bar, navigation bar and camera cutout on
            // phones, so fullscreen video and its controls reach every edge.
            WindowCompat.setDecorFitsSystemWindows(window, false)
            window.statusBarColor = android.graphics.Color.TRANSPARENT
            window.navigationBarColor = android.graphics.Color.TRANSPARENT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                window.attributes = window.attributes.apply {
                    layoutInDisplayCutoutMode =
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R)
                            WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
                        else
                            WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.antocom.loona/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isTelevision" -> result.success(isTelevision())
                    "playbackCodecs" -> result.success(playbackCodecs())
                    "updateCacheDirectory" -> result.success(cacheDir.absolutePath)
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        val requestPermission = call.argument<Boolean>("requestPermission") ?: true
                        if (path.isNullOrEmpty()) {
                            result.error("invalid_path", "Percorso APK mancante", null)
                        } else {
                            try {
                                result.success(installApk(path, requestPermission))
                            } catch (e: Exception) {
                                result.error("install_failed", e.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.antocom.loona/tv_player")
            .setMethodCallHandler { call, result ->
                val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()
                val id = args["id"] as? String
                if (id.isNullOrEmpty()) {
                    result.error("invalid_id", "Player id mancante", null)
                    return@setMethodCallHandler
                }
                try {
                    val controller = TvPlayerRegistry.controller(id, applicationContext)
                    when (call.method) {
                        "open" -> {
                            controller.open(args)
                            result.success(null)
                        }
                        "play" -> {
                            controller.play()
                            result.success(null)
                        }
                        "pause" -> {
                            controller.pause()
                            result.success(null)
                        }
                        "seekTo" -> {
                            controller.seekTo((args["ms"] as? Number)?.toLong() ?: 0L)
                            result.success(null)
                        }
                        "setRate" -> {
                            controller.setRate((args["rate"] as? Number)?.toFloat() ?: 1f)
                            result.success(null)
                        }
                        "setFill" -> {
                            controller.setFill(args["fill"] == true)
                            result.success(null)
                        }
                        "setSubtitle" -> {
                            controller.setSubtitle((args["subtitleId"] as? String) ?: "off")
                            result.success(null)
                        }
                        "setAudio" -> {
                            controller.setAudio(
                                args["language"] as? String,
                                (args["occurrence"] as? Number)?.toInt() ?: 0,
                            )
                            result.success(null)
                        }
                        "release" -> {
                            controller.release()
                            TvPlayerRegistry.controllers.remove(id)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("player_error", e.message, null)
                }
            }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.antocom.loona/tv_player_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    TvPlayerRegistry.eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    TvPlayerRegistry.eventSink = null
                }
            })
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.antocom.loona/tv_player",
            TvPlayerViewFactory(),
        )
    }
}
