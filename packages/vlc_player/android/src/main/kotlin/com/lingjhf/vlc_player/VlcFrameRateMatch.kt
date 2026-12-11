package com.lingjhf.vlc_player

import android.app.Activity
import android.os.Build
import android.view.Display
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * Puts a television on a refresh rate the video's frame rate divides.
 *
 * A 24 fps film on a 60 Hz panel can't show every frame for the same time: it
 * alternates three refreshes and two (3:2 pulldown), and a slow pan visibly
 * stutters - the "lag" a TV viewer reports with nothing dropped anywhere.
 * Kodi, Nova and Just Player all offer this switch, and Android TV's own
 * players do it through the surface. This player's picture reaches the screen
 * through a TextureView composited by Flutter, which has no surface of its own
 * to ask with, so the activity's window asks instead: its
 * `preferredDisplayModeId`, the window-level request every Android since 6.0
 * honours.
 *
 * Only modes of the same resolution are candidates, so the panel never
 * changes resolution for a frame rate. [Policy.SEAMLESS] goes further and
 * takes only a rate the display says it reaches without blanking (Android 12
 * and later report which); [Policy.ALWAYS] accepts the second or two of black
 * some televisions show while their HDMI link retrains.
 *
 * Main thread only, as the window is.
 */
internal class VlcFrameRateMatch(private val policy: Policy) {
    enum class Policy {
        OFF,
        SEAMLESS,
        ALWAYS,
        ;

        companion object {
            /** The creation parameter's value; anything unknown is off. */
            fun from(raw: Any?): Policy = when (raw) {
                "seamless" -> SEAMLESS
                "always" -> ALWAYS
                else -> OFF
            }
        }
    }

    /** The window this has asked of, until [release]. */
    private var askedOf: Activity? = null

    /** Whether the media now playing has been dealt with, either way. */
    private var settled = false

    /** Reads of a media that had no frame rate yet. */
    private var misses = 0

    /** Whether there is anything to do for the media now playing. */
    val wanted: Boolean
        get() = policy != Policy.OFF && !settled

    /** A new media: its frame rate is asked for afresh. */
    fun mediaChanged() {
        settled = false
        misses = 0
    }

    /**
     * Offers the frame rate libVLC reports for the media now playing, which
     * is zero until its stream has said. Gives up after [MAX_MISSES] offers
     * of nothing, so a stream that never says costs nothing for long.
     */
    fun offer(activity: Activity?, frameRate: Double) {
        if (!wanted) return
        if (!(frameRate > 0.0) || frameRate > VlcDisplayModes.MAX_FRAME_RATE) {
            misses += 1
            if (misses >= MAX_MISSES) settled = true
            return
        }
        settled = true
        if (activity == null) return
        val modeId = runCatching { pickFor(activity, frameRate) }.getOrNull() ?: return
        val window = activity.window ?: return
        val attributes = window.attributes
        if (attributes.preferredDisplayModeId == modeId) return
        attributes.preferredDisplayModeId = modeId
        window.attributes = attributes
        askedOf = if (modeId == VlcDisplayModes.SYSTEM_CHOICE) null else activity
    }

    /** Hands the display back to the system's own choice. */
    fun release() {
        val activity = askedOf ?: return
        askedOf = null
        val window = activity.window ?: return
        val attributes = window.attributes
        if (attributes.preferredDisplayModeId == 0) return
        attributes.preferredDisplayModeId = 0
        window.attributes = attributes
    }

    private fun pickFor(activity: Activity, frameRate: Double): Int? {
        @Suppress("DEPRECATION")
        val display: Display = (
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) activity.display else null
            ) ?: activity.windowManager.defaultDisplay ?: return null
        val current = display.mode ?: return null
        val seamless: Set<Float>? = when {
            policy == Policy.ALWAYS -> null
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.S ->
                current.alternativeRefreshRates.toSet()
            // Nothing to say which switches blank the screen: none is seamless.
            else -> emptySet()
        }
        return VlcDisplayModes.pick(
            current = current.toMode(),
            modes = display.supportedModes.map { it.toMode() },
            frameRate = frameRate,
            seamlessRates = seamless,
        )
    }

    private fun Display.Mode.toMode() = VlcDisplayModes.Mode(
        id = modeId,
        width = physicalWidth,
        height = physicalHeight,
        refreshRate = refreshRate,
    )

    companion object {
        /** About ten seconds of position reports. */
        const val MAX_MISSES = 40
    }
}

/** The arithmetic of [VlcFrameRateMatch], apart from Android's types. */
internal object VlcDisplayModes {
    data class Mode(val id: Int, val width: Int, val height: Int, val refreshRate: Float)

    /** Above this a "frame rate" is a stream's misreport, not a film. */
    const val MAX_FRAME_RATE = 120.0

    /** `preferredDisplayModeId`'s "no preference": the system chooses. */
    const val SYSTEM_CHOICE = 0

    /**
     * Whether [refreshRate] shows every frame of [frameRate] for the same
     * number of refreshes. 0.01 Hz per refresh tells 23.976 from 24 and
     * 59.94 from 60, which a viewer can see the difference of: one repeated
     * frame every 42 seconds.
     */
    fun divides(refreshRate: Double, frameRate: Double): Boolean {
        if (!(refreshRate > 0.0) || !(frameRate > 0.0)) return false
        val times = (refreshRate / frameRate).roundToInt()
        if (times < 1) return false
        return abs(refreshRate - times * frameRate) <= 0.01 * times
    }

    /**
     * The mode to ask for; null to leave the display as it is, because its
     * current rate already suits; [SYSTEM_CHOICE] when no mode of the current
     * resolution suits, so a rate asked for an earlier media - 24 Hz for a
     * film, say, ahead of a 25 fps episode - is not kept for one it fits
     * even worse than the panel's own.
     *
     * [seamlessRates] restricts the choice to rates the current mode reaches
     * without blanking; null allows any. Among the rates that suit, the
     * highest: 120 Hz over 24 Hz for a 24 fps film keeps the controls drawn
     * over it smooth, and 50 Hz over 25 Hz spares the flicker.
     */
    fun pick(current: Mode, modes: List<Mode>, frameRate: Double, seamlessRates: Set<Float>?): Int? {
        if (divides(current.refreshRate.toDouble(), frameRate)) return null
        return modes
            .asSequence()
            .filter { it.width == current.width && it.height == current.height }
            .filter { divides(it.refreshRate.toDouble(), frameRate) }
            .filter { mode ->
                seamlessRates == null || seamlessRates.any { abs(it - mode.refreshRate) < 0.01f }
            }
            .maxByOrNull { it.refreshRate }
            ?.id
            ?: SYSTEM_CHOICE
    }
}
