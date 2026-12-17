package com.apparence.camerawesome.utils

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LocationFixPolicyTest {
    private fun qualifies(
        hasFix: Boolean = true,
        ageMs: Long = 5_000L,
        hasAccuracy: Boolean = true,
        accuracyM: Float = 12f,
        precise: Boolean = true,
    ) = LocationFixPolicy.qualifies(hasFix, ageMs, hasAccuracy, accuracyM, precise)

    @Test fun freshAccurateFixWithPreciseGrantTags() = assertTrue(qualifies())
    @Test fun approximateGrantNeverTags() = assertFalse(qualifies(precise = false))
    @Test fun noFixYetMeansNoLocation() = assertFalse(qualifies(hasFix = false))
    @Test fun fixExactly60sOldQualifies() = assertTrue(qualifies(ageMs = 60_000L))
    @Test fun fixOlderThan60sIsStale() = assertFalse(qualifies(ageMs = 60_001L))
    @Test fun fixAccurateTo100mQualifies() = assertTrue(qualifies(accuracyM = 100f))
    @Test fun fixLessAccurateThan100mIsRefused() = assertFalse(qualifies(accuracyM = 100.5f))
    @Test fun fixWithoutAccuracyIsRefused() = assertFalse(qualifies(hasAccuracy = false))
}
