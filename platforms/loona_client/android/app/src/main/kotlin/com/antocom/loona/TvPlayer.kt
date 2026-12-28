package com.antocom.loona

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.view.LayoutInflater
import android.view.View
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.PlayerView
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * Holds the native TV player views and the current event sink. The Flutter TV
 * player talks to one controller at a time through the tv_player channel.
 */
object TvPlayerRegistry {
    val views = mutableMapOf<String, PlayerView>()
    val controllers = mutableMapOf<String, TvPlayerController>()
    var eventSink: EventChannel.EventSink? = null

    fun controller(id: String, context: Context): TvPlayerController =
        controllers.getOrPut(id) { TvPlayerController(context.applicationContext, id) }

    fun viewCreated(playerId: String, viewId: String) {
        controllers[playerId]?.onViewAvailable(viewId)
    }

    fun detachView(viewId: String) {
        views.remove(viewId)
        controllers.values.forEach { it.onViewDisposed(viewId) }
    }
}

class TvPlayerViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val map = args as? Map<*, *>
        val playerId = map?.get("id") as? String
        val id =
            ((map?.get("viewId") as? String)?.takeIf { it.isNotEmpty() } ?: playerId) ?: ""
        // Android TV uses SurfaceView, the same output path as the official
        // Emby app: it is composited by the system at full display resolution
        // with exact frame timing, so playback is smooth. "texture" is the
        // fallback for devices where a SurfaceView never shows a frame.
        val texture = (map?.get("surface") as? String) == "texture"
        val layout =
            if (texture) R.layout.loona_player_texture_view else R.layout.loona_player_view
        val view = LayoutInflater.from(context).inflate(layout, null) as PlayerView
        // Subtitles are drawn by Flutter above the controls: turn off the
        // native SubtitleView so every cue appears only once.
        view.subtitleView?.visibility = View.GONE
        if (id.isNotEmpty()) TvPlayerRegistry.views[id] = view
        if (!playerId.isNullOrEmpty() && id.isNotEmpty()) {
            TvPlayerRegistry.viewCreated(playerId, id)
        }
        return object : PlatformView {
            override fun getView(): View = view
            override fun dispose() {
                if (id.isNotEmpty()) TvPlayerRegistry.detachView(id)
            }
        }
    }
}

/**
 * Media3 ExoPlayer controller for the Android TV player. It plays direct
 * streams and HLS transcodes with hardware decoding, selects the audio track
 * natively and loads the Emby text subtitles as WebVTT sidecar tracks.
 */
class TvPlayerController(private val context: Context, private val id: String) {
    private var player: ExoPlayer? = null
    private var view: PlayerView? = null
    private var viewId: String? = null
    private var usingTexture = false
    private var firstFrameRendered = false
    private var resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
    private val handler = Handler(Looper.getMainLooper())
    private var pendingAudioLanguage: String? = null
    private var pendingAudioOccurrence = 0
    private var pendingSubtitleId: String? = "off"
    private var audioApplied = true
    private var textApplied = false

    private val ticker =
        object : Runnable {
            override fun run() {
                val current = player ?: return
                val duration = current.duration
                emit(
                    mapOf(
                        "type" to "position",
                        "ms" to current.currentPosition.coerceAtLeast(0L),
                        "durationMs" to if (duration > 0) duration else 0L,
                    )
                )
                handler.postDelayed(this, 250L)
            }
        }

    private val listener =
        object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                when (state) {
                    Player.STATE_BUFFERING -> {
                        handler.removeCallbacks(surfaceWatchdog)
                        emit(mapOf("type" to "buffering", "value" to true))
                    }
                    Player.STATE_READY -> {
                        emit(mapOf("type" to "buffering", "value" to false))
                        val duration = player?.duration ?: 0L
                        if (duration > 0) emit(mapOf("type" to "duration", "ms" to duration))
                        scheduleSurfaceWatchdog()
                    }
                    Player.STATE_ENDED -> emit(mapOf("type" to "ended"))
                }
            }

            override fun onIsPlayingChanged(isPlaying: Boolean) {
                emit(mapOf("type" to "playing", "value" to isPlaying))
                if (isPlaying) scheduleSurfaceWatchdog()
                else handler.removeCallbacks(surfaceWatchdog)
            }

            override fun onRenderedFirstFrame() {
                firstFrameRendered = true
                handler.removeCallbacks(surfaceWatchdog)
                emit(mapOf("type" to "firstFrame"))
            }

            override fun onTracksChanged(tracks: Tracks) {
                applyPendingSelection(tracks.groups)
            }

            override fun onCues(cueGroup: androidx.media3.common.text.CueGroup) {
                // The TV subtitles are drawn by Flutter so they keep the Loona
                // look and stay above the control bar.
                val text =
                    cueGroup.cues
                        .mapNotNull { it.text?.toString()?.trim() }
                        .filter { it.isNotEmpty() }
                        .joinToString("\n")
                emit(mapOf("type" to "cues", "text" to text))
            }

            override fun onPlayerError(error: androidx.media3.common.PlaybackException) {
                emit(mapOf("type" to "error", "message" to friendlyError(error)))
            }
        }

    /**
     * A SurfaceView that never presents a frame is a silent failure on some
     * devices. When the player is ready and playing but no frame arrived, ask
     * Flutter to rebuild the view with a TextureView.
     */
    private val surfaceWatchdog =
        Runnable {
            val current = player ?: return@Runnable
            if (usingTexture || firstFrameRendered) return@Runnable
            if (!current.playWhenReady || current.playbackState != Player.STATE_READY) {
                return@Runnable
            }
            val hasVideo = current.currentTracks.groups.any { it.type == C.TRACK_TYPE_VIDEO }
            if (!hasVideo) return@Runnable
            emit(mapOf("type" to "surfaceFailed"))
        }

    private fun scheduleSurfaceWatchdog() {
        if (usingTexture || firstFrameRendered) return
        handler.removeCallbacks(surfaceWatchdog)
        handler.postDelayed(surfaceWatchdog, 3500L)
    }

    private fun emit(data: Map<String, Any?>) {
        val payload = HashMap<String, Any?>(data)
        payload["id"] = id
        handler.post { TvPlayerRegistry.eventSink?.success(payload) }
    }

    fun open(args: Map<*, *>) {
        releasePlayer()
        val url = args["url"] as? String ?: throw IllegalArgumentException("url")
        val headers = HashMap<String, String>()
        (args["headers"] as? Map<*, *>)?.forEach { (key, value) ->
            if (key is String && value is String) headers[key] = value
        }
        val http =
            DefaultHttpDataSource.Factory()
                .setDefaultRequestProperties(headers)
                .setConnectTimeoutMs(15000)
                .setReadTimeoutMs(15000)
                .setAllowCrossProtocolRedirects(true)

        val mediaBuilder = MediaItem.Builder().setUri(Uri.parse(url)).setMediaId(url)
        if (args["hls"] == true) mediaBuilder.setMimeType(MimeTypes.APPLICATION_M3U8)
        val subtitleConfigs = ArrayList<MediaItem.SubtitleConfiguration>()
        val subtitles = args["subtitles"] as? List<*> ?: emptyList<Any?>()
        for (raw in subtitles) {
            val entry = raw as? Map<*, *> ?: continue
            val subUrl = entry["url"] as? String ?: continue
            val builder =
                MediaItem.SubtitleConfiguration.Builder(Uri.parse(subUrl))
                    .setMimeType(MimeTypes.TEXT_VTT)
                    .setId((entry["id"] as? String) ?: "")
                    .setLabel((entry["label"] as? String) ?: "")
            val language = (entry["language"] as? String)?.trim().orEmpty()
            if (language.isNotEmpty()) builder.setLanguage(language)
            subtitleConfigs.add(builder.build())
        }
        if (subtitleConfigs.isNotEmpty()) {
            mediaBuilder.setSubtitleConfigurations(subtitleConfigs)
        }
        val item = mediaBuilder.build()
        // DefaultMediaSourceFactory merges the WebVTT sidecars of the
        // subtitle configurations with the HLS or progressive stream.
        val source: MediaSource = DefaultMediaSourceFactory(http).createMediaSource(item)

        val exo =
            ExoPlayer.Builder(context)
                .setMediaSourceFactory(DefaultMediaSourceFactory(http))
                .build()
        player = exo
        pendingAudioLanguage = (args["audioLanguage"] as? String)?.takeIf { it.isNotEmpty() }
        pendingAudioOccurrence = (args["audioOccurrence"] as? Number)?.toInt() ?: 0
        pendingSubtitleId = (args["subtitleId"] as? String) ?: "off"
        audioApplied = pendingAudioLanguage == null
        textApplied = false
        usingTexture = args["surface"] == "texture"
        firstFrameRendered = false
        viewId = (args["viewId"] as? String)?.takeIf { it.isNotEmpty() } ?: id
        exo.setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(C.USAGE_MEDIA)
                .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
                .build(),
            true,
        )
        exo.addListener(listener)
        val rate = (args["rate"] as? Number)?.toFloat() ?: 1f
        exo.setPlaybackSpeed(rate.coerceIn(0.25f, 4f))

        resizeMode =
            if (args["fill"] == true) AspectRatioFrameLayout.RESIZE_MODE_ZOOM
            else AspectRatioFrameLayout.RESIZE_MODE_FIT
        val attached = viewId?.let { TvPlayerRegistry.views[it] }
        if (attached != null) attach(attached, exo)
        val startMs = (args["startMs"] as? Number)?.toLong() ?: 0L
        exo.setMediaSource(source, startMs.coerceAtLeast(0L))
        exo.playWhenReady = true
        exo.prepare()
        handler.removeCallbacks(ticker)
        handler.post(ticker)
    }

    private fun attach(target: PlayerView, exo: ExoPlayer) {
        view = target
        target.subtitleView?.visibility = View.GONE
        target.keepScreenOn = true
        target.setKeepContentOnPlayerReset(true)
        target.resizeMode = resizeMode
        target.player = exo
    }

    /** Called when a platform view is created after open() was already sent. */
    fun onViewAvailable(createdViewId: String) {
        if (viewId != createdViewId) return
        val target = TvPlayerRegistry.views[createdViewId] ?: return
        val current = player
        if (current != null) {
            attach(target, current)
        } else {
            view = target
            target.resizeMode = resizeMode
        }
    }

    fun onViewDisposed(disposedViewId: String) {
        if (viewId != disposedViewId) return
        view?.player = null
        view = null
    }

    fun play() {
        player?.playWhenReady = true
    }

    fun pause() {
        player?.playWhenReady = false
    }

    fun seekTo(ms: Long) {
        player?.seekTo(ms.coerceAtLeast(0L))
    }

    fun setRate(rate: Float) {
        player?.setPlaybackSpeed(rate.coerceIn(0.25f, 4f))
    }

    fun setFill(fill: Boolean) {
        resizeMode =
            if (fill) AspectRatioFrameLayout.RESIZE_MODE_ZOOM
            else AspectRatioFrameLayout.RESIZE_MODE_FIT
        view?.resizeMode = resizeMode
    }

    fun setSubtitle(subtitleId: String) {
        pendingSubtitleId = subtitleId
        val current = player ?: return
        val textGroups = current.currentTracks.groups.filter { it.type == C.TRACK_TYPE_TEXT }
        val builder = current.trackSelectionParameters.buildUpon()
        builder.clearOverridesOfType(C.TRACK_TYPE_TEXT)
        if (subtitleId == "off") {
            textApplied = true
            builder.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
        } else {
            val match = findTrack(textGroups, subtitleId)
            if (match != null) {
                textApplied = true
                builder.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                builder.setOverrideForType(
                    TrackSelectionOverride(match.first.mediaTrackGroup, match.second)
                )
            } else {
                // Tracks are not ready yet: apply the selection when they are.
                textApplied = false
            }
        }
        current.trackSelectionParameters = builder.build()
    }

    fun setAudio(language: String?, occurrence: Int) {
        pendingAudioLanguage = language
        pendingAudioOccurrence = occurrence
        audioApplied = true
        val current = player ?: return
        val audioGroups =
            current.currentTracks.groups.filter { it.type == C.TRACK_TYPE_AUDIO }
        val match = findAudio(audioGroups, language, occurrence) ?: return
        val builder = current.trackSelectionParameters.buildUpon()
        builder.clearOverridesOfType(C.TRACK_TYPE_AUDIO)
        if (!language.isNullOrEmpty()) builder.setPreferredAudioLanguage(normalizeLanguage(language))
        builder.setOverrideForType(
            TrackSelectionOverride(match.first.mediaTrackGroup, match.second)
        )
        current.trackSelectionParameters = builder.build()
    }

    private fun applyPendingSelection(groups: List<Tracks.Group>) {
        val current = player ?: return
        if (groups.isEmpty()) return
        val builder = current.trackSelectionParameters.buildUpon()
        var changed = false
        if (!audioApplied) {
            val audioGroups = groups.filter { it.type == C.TRACK_TYPE_AUDIO }
            if (audioGroups.isNotEmpty()) {
                val match = findAudio(audioGroups, pendingAudioLanguage, pendingAudioOccurrence)
                if (match != null) {
                    builder.clearOverridesOfType(C.TRACK_TYPE_AUDIO)
                    builder.setOverrideForType(
                        TrackSelectionOverride(match.first.mediaTrackGroup, match.second)
                    )
                    changed = true
                }
                audioApplied = true
            }
        }
        if (!textApplied) {
            val wanted = pendingSubtitleId ?: "off"
            if (wanted == "off") {
                builder.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                builder.clearOverridesOfType(C.TRACK_TYPE_TEXT)
                textApplied = true
                changed = true
            } else {
                val textGroups = groups.filter { it.type == C.TRACK_TYPE_TEXT }
                val match = findTrack(textGroups, wanted)
                if (match != null) {
                    builder.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                    builder.clearOverridesOfType(C.TRACK_TYPE_TEXT)
                    builder.setOverrideForType(
                        TrackSelectionOverride(match.first.mediaTrackGroup, match.second)
                    )
                    textApplied = true
                    changed = true
                } else if (textGroups.isNotEmpty()) {
                    // The tracks are ready but the requested sidecar is not
                    // there: keep embedded subtitles off.
                    builder.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                    builder.clearOverridesOfType(C.TRACK_TYPE_TEXT)
                    textApplied = true
                    changed = true
                }
            }
        }
        if (changed) current.trackSelectionParameters = builder.build()
    }

    private fun findTrack(
        groups: List<Tracks.Group>,
        formatId: String,
    ): Pair<Tracks.Group, Int>? {
        for (group in groups) {
            for (index in 0 until group.length) {
                val actual = group.getTrackFormat(index).id?.trim() ?: continue
                val wanted = formatId.trim()
                // Media3 prefixes the sidecar format id with its group index
                // (for example "13:sub17"), so accept both forms.
                if (actual == wanted || actual.endsWith(":$wanted")) return group to index
            }
        }
        return null
    }

    private fun findAudio(
        groups: List<Tracks.Group>,
        language: String?,
        occurrence: Int,
    ): Pair<Tracks.Group, Int>? {
        val wanted = normalizeLanguage(language)
        if (wanted.isEmpty()) return null
        var seen = 0
        val target = occurrence.coerceAtLeast(0)
        for (group in groups) {
            for (index in 0 until group.length) {
                val actual = normalizeLanguage(group.getTrackFormat(index).language)
                if (actual.isNotEmpty() && actual == wanted) {
                    if (seen == target) return group to index
                    seen++
                }
            }
        }
        return null
    }

    private fun normalizeLanguage(value: String?): String {
        if (value.isNullOrBlank()) return ""
        val base =
            value.trim().lowercase().replace('_', '-').substringBefore('-')
        return iso639[base] ?: base
    }

    private fun friendlyError(error: androidx.media3.common.PlaybackException): String {
        val code = error.errorCode
        return when (code) {
            androidx.media3.common.PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED,
            androidx.media3.common.PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT,
            androidx.media3.common.PlaybackException.ERROR_CODE_IO_NO_PERMISSION,
            androidx.media3.common.PlaybackException.ERROR_CODE_IO_CLEARTEXT_NOT_PERMITTED,
            androidx.media3.common.PlaybackException.ERROR_CODE_IO_FILE_NOT_FOUND,
            androidx.media3.common.PlaybackException.ERROR_CODE_IO_BAD_HTTP_STATUS ->
                "Connessione al server non riuscita."
            androidx.media3.common.PlaybackException.ERROR_CODE_DECODING_FORMAT_UNSUPPORTED,
            androidx.media3.common.PlaybackException.ERROR_CODE_DECODER_INIT_FAILED,
            androidx.media3.common.PlaybackException.ERROR_CODE_DECODING_FAILED ->
                "Formato non supportato dal dispositivo."
            else -> "Riproduzione non riuscita."
        }
    }

    private fun releasePlayer() {
        handler.removeCallbacks(ticker)
        handler.removeCallbacks(surfaceWatchdog)
        val current = player
        player = null
        firstFrameRendered = false
        if (current != null) {
            current.removeListener(listener)
            view?.player = null
            current.release()
        }
        view = null
    }

    fun release() {
        releasePlayer()
        viewId = null
    }

    companion object {
        private val iso639 =
            mapOf(
                "ara" to "ar",
                "deu" to "de",
                "ger" to "de",
                "eng" to "en",
                "spa" to "es",
                "fra" to "fr",
                "fre" to "fr",
                "ita" to "it",
                "jpn" to "ja",
                "kor" to "ko",
                "nld" to "nl",
                "dut" to "nl",
                "por" to "pt",
                "rus" to "ru",
                "zho" to "zh",
                "chi" to "zh",
            )
    }
}
