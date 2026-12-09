package com.monetizer.app.sitewatch

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofenceStatusCodes
import com.google.android.gms.location.GeofencingEvent
import kotlin.concurrent.thread

/**
 * The system says the phone crossed the circle, or that it cannot watch it any more because
 * location was turned off. The change is sent at once, or queued for the next report.
 */
class SiteWatchGeofenceReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val store = SiteWatchStore(context)
        val config = store.config() ?: return
        val geofence = GeofencingEvent.fromIntent(intent) ?: return
        val event = if (geofence.hasError()) {
            if (geofence.errorCode != GeofenceStatusCodes.GEOFENCE_NOT_AVAILABLE) return
            store.lastLocationOn = false
            SiteWatchApi.event("LOCATION_OFF", null, null, false)
        } else {
            val fix = geofence.triggeringLocation
            val distance = fix?.let { SiteWatchService.distanceTo(config, it) }
            val accuracy = fix?.accuracy?.toInt()
            val mock = fix?.let { SiteWatchService.isMock(it) } ?: false
            when (geofence.geofenceTransition) {
                Geofence.GEOFENCE_TRANSITION_EXIT -> {
                    store.lastInside = false
                    SiteWatchApi.event("EXIT", distance, accuracy, mock)
                }
                Geofence.GEOFENCE_TRANSITION_ENTER -> {
                    store.lastInside = true
                    SiteWatchApi.event("ENTER", distance, accuracy, mock)
                }
                else -> return
            }
        }
        store.enqueue(event)
        val pending = goAsync()
        thread {
            try {
                SiteWatchService.settle(context, config, SiteWatchApi.Result.Answered(true))
            } finally {
                pending.finish()
            }
        }
    }

    companion object {
        fun pendingIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, SiteWatchGeofenceReceiver::class.java),
            // Play services fills in the event, so the intent must stay mutable.
            PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0),
        )
    }
}

/** A restart during the shift picks the watch up again; geofences do not survive a reboot. */
class SiteWatchBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED &&
            intent.action != "android.intent.action.MY_PACKAGE_REPLACED"
        ) return
        if (SiteWatchStore(context).config() == null || !SiteWatchService.hasLocation(context)) return
        SiteWatchService.start(context)
    }
}
