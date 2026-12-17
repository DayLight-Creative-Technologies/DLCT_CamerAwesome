package com.apparence.camerawesome.utils

/**
 * DLCT (2.7.2+dlct.4): whether a location fix may tag a capture (photo, or a video at record start).
 *
 * The grant must be precise (ACCESS_FINE_LOCATION: an approximate-only grant never tags, whatever the fix),
 * and the fix must exist, report an accuracy no worse than [MAX_HORIZONTAL_ACCURACY_M] and be no older than
 * [MAX_FIX_AGE_MS] at capture time. A capture never waits for a fix and never carries a stale one.
 * Pure Kotlin, so it is tested on the JVM (android/src/test/run_location_fix_policy_tests.sh).
 */
object LocationFixPolicy {
    const val MAX_FIX_AGE_MS = 60_000L
    const val MAX_HORIZONTAL_ACCURACY_M = 100f

    fun qualifies(
        hasFix: Boolean,
        fixAgeMs: Long,
        hasAccuracy: Boolean,
        horizontalAccuracyM: Float,
        preciseGranted: Boolean,
    ): Boolean = preciseGranted && hasFix && hasAccuracy &&
            horizontalAccuracyM >= 0f && horizontalAccuracyM <= MAX_HORIZONTAL_ACCURACY_M &&
            fixAgeMs <= MAX_FIX_AGE_MS
}
