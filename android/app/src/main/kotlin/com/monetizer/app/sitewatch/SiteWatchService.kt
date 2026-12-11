package com.monetizer.app.sitewatch

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import androidx.core.location.LocationManagerCompat
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import com.google.android.gms.tasks.CancellationTokenSource
import com.google.android.gms.tasks.Tasks
import java.util.concurrent.TimeUnit

/**
 * The site watch from punch-in to punch-out. A foreground service, so Android keeps it alive with
 * its fixed notification; it holds a cheap, coarse location request only to stay alive, and every
 * few minutes takes one fine reading, works out the distance from each of the watch's sites and
 * reports them. Each circle is a geofence the system watches ([SiteWatchGeofenceReceiver]); the
 * phone is inside while inside any of them.
 */
class SiteWatchService : Service() {
    private lateinit var store: SiteWatchStore
    private lateinit var worker: Handler
    private var tickScheduled = false

    private val keepAlive = object : LocationCallback() {
        override fun onLocationResult(result: LocationResult) {}
    }

    /** Location turned off or on while the watch runs. */
    private val providers = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            worker.post { tick() }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        store = SiteWatchStore(this)
        worker = Handler(HandlerThread("site-watch").apply { start() }.looper)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val config = store.config()
        if (config == null || !hasLocation(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        ServiceCompat.startForeground(
            this,
            NOTIFICATION_ID,
            notification(config),
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION else 0,
        )
        if (intent?.action == ACTION_START) {
            registerGeofence(this, config)
            startKeepAlive(config)
            ContextCompat.registerReceiver(
                this,
                providers,
                IntentFilter(LocationManager.PROVIDERS_CHANGED_ACTION),
                ContextCompat.RECEIVER_NOT_EXPORTED,
            )
        }
        worker.post { tick() }
        return START_STICKY
    }

    override fun onDestroy() {
        runCatching { unregisterReceiver(providers) }
        LocationServices.getFusedLocationProviderClient(this).removeLocationUpdates(keepAlive)
        worker.removeCallbacksAndMessages(null)
        worker.looper.quitSafely()
        super.onDestroy()
    }

    @SuppressLint("MissingPermission")
    private fun startKeepAlive(config: SiteWatchStore.Config) {
        val every = TimeUnit.MINUTES.toMillis(config.heartbeatMin.toLong())
        val request = LocationRequest.Builder(Priority.PRIORITY_LOW_POWER, every)
            .setMinUpdateIntervalMillis(every / 2)
            .build()
        LocationServices.getFusedLocationProviderClient(this)
            .requestLocationUpdates(request, keepAlive, worker.looper)
    }

    /** One reading and one report, then the next in [SiteWatchStore.Config.heartbeatMin]. */
    @SuppressLint("MissingPermission")
    private fun tick() {
        val config = store.config() ?: return stopWatch(this)
        if (!tickScheduled) {
            tickScheduled = true
            worker.postDelayed({
                tickScheduled = false
                tick()
            }, TimeUnit.MINUTES.toMillis(config.heartbeatMin.toLong()))
        }
        val manager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        val locationOn = LocationManagerCompat.isLocationEnabled(manager) && hasLocation(this)
        var distances = emptyList<SiteDistance>()
        var accuracy: Int? = null
        var mock = false
        if (locationOn) {
            val fix: Location? = runCatching {
                Tasks.await(
                    LocationServices.getFusedLocationProviderClient(this)
                        .getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, CancellationTokenSource().token),
                    30,
                    TimeUnit.SECONDS,
                )
            }.getOrNull()
            if (fix != null) {
                distances = distances(config, fix)
                accuracy = fix.accuracy.toInt()
                mock = isMock(fix)
            }
        }
        val result = SiteWatchApi.heartbeat(config, locationOn, distances, accuracy, mock)
        val inside = SiteWatchRules.decisive(distances, accuracy, mock)
        if (result is SiteWatchApi.Result.Offline) {
            // What the server would have learned from this reading waits as an event.
            if (!locationOn && store.lastLocationOn)
                store.enqueue(SiteWatchApi.event("LOCATION_OFF", emptyList(), null, false))
            if (inside != null && inside != store.lastInside)
                store.enqueue(SiteWatchApi.event(if (inside) "ENTER" else "EXIT", distances, accuracy, mock))
        }
        store.lastLocationOn = locationOn
        inside?.let { store.lastInside = it }
        settle(this, config, result)
    }

    private fun notification(config: SiteWatchStore.Config): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "مراقبة موقع العمل", NotificationManager.IMPORTANCE_LOW),
            )
        val open = packageManager.getLaunchIntentForPackage(packageName)
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle("تسجيل الحضور مفعّل حتى الانصراف")
            .setContentText("مراقبة التواجد في ${config.locationName}")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(
                open?.let { PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_IMMUTABLE) },
            )
            .build()
    }

    companion object {
        const val ACTION_START = "com.monetizer.app.sitewatch.START"
        private const val CHANNEL_ID = "site_watch"
        private const val NOTIFICATION_ID = 4107

        /** The geofence of an old single-circle watch; each site's own is its location id. */
        private const val GEOFENCE_ID = "site"

        fun start(context: Context) {
            ContextCompat.startForegroundService(
                context,
                Intent(context, SiteWatchService::class.java).setAction(ACTION_START),
            )
        }

        fun stopWatch(context: Context) {
            // Every circle this app registered, whatever its id.
            LocationServices.getGeofencingClient(context)
                .removeGeofences(SiteWatchGeofenceReceiver.pendingIntent(context))
            SiteWatchStore(context).clear()
            context.stopService(Intent(context, SiteWatchService::class.java))
        }

        fun hasLocation(context: Context): Boolean =
            ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) ==
                PackageManager.PERMISSION_GRANTED

        @SuppressLint("MissingPermission")
        fun registerGeofence(context: Context, config: SiteWatchStore.Config) {
            // The punch site comes first, so it is always among them.
            val fences = config.sites.take(SiteWatchRules.MAX_GEOFENCES).map { site ->
                Geofence.Builder()
                    .setRequestId(site.id ?: GEOFENCE_ID)
                    .setCircularRegion(site.lat, site.lng, site.radiusM.toFloat())
                    .setExpirationDuration(Geofence.NEVER_EXPIRE)
                    .setTransitionTypes(Geofence.GEOFENCE_TRANSITION_ENTER or Geofence.GEOFENCE_TRANSITION_EXIT)
                    .build()
            }
            val request = GeofencingRequest.Builder()
                // Already inside at the punch: no ENTER for it.
                .setInitialTrigger(0)
                .addGeofences(fences)
                .build()
            LocationServices.getGeofencingClient(context)
                .addGeofences(request, SiteWatchGeofenceReceiver.pendingIntent(context))
        }

        /** The fix's distance from each of the watch's circles. */
        fun distances(config: SiteWatchStore.Config, fix: Location): List<SiteDistance> =
            config.sites.map { site ->
                val out = FloatArray(1)
                Location.distanceBetween(site.lat, site.lng, fix.latitude, fix.longitude, out)
                SiteDistance(site, out[0].toInt())
            }

        fun isMock(fix: Location): Boolean =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) fix.isMock
            else @Suppress("DEPRECATION") fix.isFromMockProvider

        /** After a report: send what waited, or stop when the server ended the watch. */
        fun settle(context: Context, config: SiteWatchStore.Config, result: SiteWatchApi.Result) {
            val store = SiteWatchStore(context)
            when (result) {
                SiteWatchApi.Result.Rejected -> stopWatch(context)
                is SiteWatchApi.Result.Answered -> {
                    if (!result.open) return stopWatch(context)
                    val queued = store.queued()
                    if (queued.length() == 0) return
                    when (val sent = SiteWatchApi.events(config, queued)) {
                        is SiteWatchApi.Result.Answered -> {
                            store.dropQueued(queued.length())
                            if (!sent.open) stopWatch(context)
                        }
                        SiteWatchApi.Result.Rejected -> stopWatch(context)
                        SiteWatchApi.Result.Offline -> {}
                    }
                }
                SiteWatchApi.Result.Offline -> {}
            }
        }
    }
}
