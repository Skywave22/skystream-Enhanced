package com.lingjhf.vlc_player

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Which display mode a television is asked for, for which frame rate. */
internal class VlcDisplayModesTest {
    private fun mode(id: Int, rate: Float, width: Int = 1920, height: Int = 1080) =
        VlcDisplayModes.Mode(id, width, height, rate)

    private val tv1080 = listOf(
        mode(1, 60f),
        mode(2, 59.94f),
        mode(3, 50f),
        mode(4, 24f),
        mode(5, 23.976f),
        mode(6, 60f, 3840, 2160),
        mode(7, 24f, 3840, 2160),
    )

    @Test
    fun divides_tellsNtscRatesFromWholeOnes() {
        assertTrue(VlcDisplayModes.divides(60.0, 30.0))
        assertTrue(VlcDisplayModes.divides(59.94006, 30000.0 / 1001))
        assertTrue(VlcDisplayModes.divides(23.976025, 24000.0 / 1001))
        assertTrue(VlcDisplayModes.divides(120.0, 24.0))
        assertFalse(VlcDisplayModes.divides(24.0, 24000.0 / 1001))
        assertFalse(VlcDisplayModes.divides(60.0, 24.0))
        assertFalse(VlcDisplayModes.divides(50.0, 30.0))
        assertFalse(VlcDisplayModes.divides(60.0, 0.0))
        assertFalse(VlcDisplayModes.divides(60.0, Double.NaN))
    }

    @Test
    fun pick_takesTheRateTheFilmDivides_atTheSameResolution() {
        assertEquals(4, VlcDisplayModes.pick(mode(1, 60f), tv1080, 24.0, seamlessRates = null))
        assertEquals(5, VlcDisplayModes.pick(mode(1, 60f), tv1080, 24000.0 / 1001, seamlessRates = null))
        assertEquals(3, VlcDisplayModes.pick(mode(1, 60f), tv1080, 25.0, seamlessRates = null))
    }

    @Test
    fun pick_leavesARateThatAlreadySuits() {
        assertNull(VlcDisplayModes.pick(mode(1, 60f), tv1080, 30.0, seamlessRates = null))
        assertNull(VlcDisplayModes.pick(mode(1, 60f), tv1080, 60.0, seamlessRates = null))
        assertNull(VlcDisplayModes.pick(mode(3, 50f), tv1080, 25.0, seamlessRates = null))
    }

    @Test
    fun pick_prefersTheHighestRateThatSuits() {
        val modes = listOf(mode(1, 60f), mode(2, 24f), mode(3, 120f), mode(4, 25f), mode(5, 50f))
        assertEquals(3, VlcDisplayModes.pick(mode(1, 60f), modes, 24.0, seamlessRates = null))
        assertEquals(5, VlcDisplayModes.pick(mode(1, 60f), modes, 25.0, seamlessRates = null))
    }

    @Test
    fun pick_onlySeamlessRatesWhenAskedTo() {
        // 24 Hz blanks the screen on this television; 50 Hz doesn't.
        val seamless = setOf(50f)
        assertEquals(
            VlcDisplayModes.SYSTEM_CHOICE,
            VlcDisplayModes.pick(mode(1, 60f), tv1080, 24.0, seamless),
        )
        assertEquals(3, VlcDisplayModes.pick(mode(1, 60f), tv1080, 25.0, seamless))
        // Android before 12 says nothing about seamless switches.
        assertEquals(
            VlcDisplayModes.SYSTEM_CHOICE,
            VlcDisplayModes.pick(mode(1, 60f), tv1080, 24.0, emptySet()),
        )
    }

    @Test
    fun pick_handsBackWhenNoRateSuits() {
        // Asked 24 Hz for a film, then a 30 fps episode: 60 Hz suits it better.
        val modes = listOf(mode(1, 60f), mode(4, 24f))
        assertEquals(1, VlcDisplayModes.pick(mode(4, 24f), modes, 30.0, seamlessRates = null))
        // A 25 fps episode suits neither: the system's own choice again.
        assertEquals(
            VlcDisplayModes.SYSTEM_CHOICE,
            VlcDisplayModes.pick(mode(4, 24f), modes, 25.0, seamlessRates = null),
        )
    }

    @Test
    fun policy_readsTheCreationParameter() {
        assertEquals(VlcFrameRateMatch.Policy.SEAMLESS, VlcFrameRateMatch.Policy.from("seamless"))
        assertEquals(VlcFrameRateMatch.Policy.ALWAYS, VlcFrameRateMatch.Policy.from("always"))
        assertEquals(VlcFrameRateMatch.Policy.OFF, VlcFrameRateMatch.Policy.from("off"))
        assertEquals(VlcFrameRateMatch.Policy.OFF, VlcFrameRateMatch.Policy.from(null))
        assertEquals(VlcFrameRateMatch.Policy.OFF, VlcFrameRateMatch.Policy.from(3))
    }

    @Test
    fun match_givesUpOnAStreamThatNeverSays() {
        val match = VlcFrameRateMatch(VlcFrameRateMatch.Policy.SEAMLESS)
        assertTrue(match.wanted)
        repeat(VlcFrameRateMatch.MAX_MISSES) { match.offer(null, 0.0) }
        assertFalse(match.wanted)
        match.mediaChanged()
        assertTrue(match.wanted)
        assertFalse(VlcFrameRateMatch(VlcFrameRateMatch.Policy.OFF).wanted)
    }
}
