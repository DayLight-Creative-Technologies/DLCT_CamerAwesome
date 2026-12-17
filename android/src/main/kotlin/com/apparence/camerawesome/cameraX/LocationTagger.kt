package com.apparence.camerawesome.cameraX

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.os.Looper
import android.os.SystemClock
import androidx.core.content.ContextCompat
import com.apparence.camerawesome.utils.LocationFixPolicy
import com.google.android.gms.location.FusedLocationProviderClient
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.Priority

/**
 * DLCT (2.7.2+dlct.4): owns location tagging for captures. Location updates run only while tagging is on and
 * ACCESS_FINE_LOCATION is granted; a capture reads the latest qualifying fix ([qualifyingFix]) and never waits for
 * one. Never asks for a permission.
 */
class LocationTagger(private val context: Context, private val client: FusedLocationProviderClient) {
    private var taggingEnabled = false
    private var updating = false
    private var latestFix: Location? = null

    private val callback = object : LocationCallback() {
        override fun onLocationResult(result: LocationResult) {
            result.lastLocation?.let { latestFix = it }
        }
    }

    private fun preciseGranted(): Boolean = ContextCompat.checkSelfPermission(
        context, Manifest.permission.ACCESS_FINE_LOCATION
    ) == PackageManager.PERMISSION_GRANTED

    /** Turns tagging on or off; on, it starts updates when the grant is precise. */
    fun setTaggingEnabled(enabled: Boolean) {
        taggingEnabled = enabled
        updateRunning()
    }

    @SuppressLint("MissingPermission")
    private fun updateRunning() {
        val shouldRun = taggingEnabled && preciseGranted()
        if (shouldRun && !updating) {
            val request = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, UPDATE_INTERVAL_MS).build()
            client.requestLocationUpdates(request, callback, Looper.getMainLooper())
            updating = true
        } else if (!shouldRun && updating) {
            client.removeLocationUpdates(callback)
            updating = false
            // The last fix is kept: LocationFixPolicy's age limit refuses it once stale, and a session re-setup
            // (photo <-> video) that toggles tagging off and on keeps a fresh fix for its first capture.
        }
    }

    /** The fix a capture taken now is tagged with, or null (LocationFixPolicy). */
    fun qualifyingFix(): Location? {
        if (!taggingEnabled) return null
        // A grant revoked or reduced to approximate since tagging started stops the updates here.
        updateRunning()
        val fix = latestFix
        val ageMs = if (fix == null) Long.MAX_VALUE
        else (SystemClock.elapsedRealtimeNanos() - fix.elapsedRealtimeNanos) / 1_000_000L
        val qualifies = LocationFixPolicy.qualifies(
            hasFix = fix != null,
            fixAgeMs = ageMs,
            hasAccuracy = fix?.hasAccuracy() == true,
            horizontalAccuracyM = fix?.accuracy ?: -1f,
            preciseGranted = preciseGranted(),
        )
        return if (qualifies) fix else null
    }

    /** Stops updates (the session closed); tagging resumes only when turned on again. */
    fun stop() = setTaggingEnabled(false)

    private companion object {
        const val UPDATE_INTERVAL_MS = 5_000L
    }
}
