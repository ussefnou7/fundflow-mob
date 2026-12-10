package com.monetizer.app.sitewatch

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.location.LocationManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The Dart side's door to the site watch (`com.monetizer.app/site_watch`). Created by
 * MainActivity, which forwards the permission answers it receives.
 */
class SiteWatchPlugin(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "com.monetizer.app/site_watch")
    private var pendingPermission: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "permission" -> result.success(permission(activity))
            "requestAlways" -> requestAlways(result)
            "batteryRestricted" -> {
                val power = activity.getSystemService(Context.POWER_SERVICE) as PowerManager
                result.success(!power.isIgnoringBatteryOptimizations(activity.packageName))
            }
            "openBatterySettings" -> {
                activity.startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                result.success(null)
            }
            "runningWatchId" -> result.success(SiteWatchStore(activity).config()?.watchId)
            "start" -> {
                val lat = call.argument<Double>("lat")!!
                val lng = call.argument<Double>("lng")!!
                val radiusM = call.argument<Int>("radiusM")!!
                SiteWatchStore(activity).save(
                    SiteWatchStore.Config(
                        baseUrl = call.argument<String>("baseUrl")!!.trimEnd('/'),
                        watchId = call.argument<String>("watchId")!!,
                        token = call.argument<String>("token")!!,
                        lat = lat,
                        lng = lng,
                        radiusM = radiusM,
                        heartbeatMin = call.argument<Int>("heartbeatMin")!!,
                        locationName = call.argument<String>("locationName") ?: "",
                        sites = sites(call.argument<List<Any?>>("sites"))
                            .ifEmpty { listOf(WatchSite(null, lat, lng, radiusM)) },
                    ),
                )
                SiteWatchService.start(activity)
                result.success(null)
            }
            "stop" -> {
                SiteWatchService.stopWatch(activity)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /**
     * Location while in use first; then, on Android 10, the same dialog offers «all the time»,
     * and from Android 11 the system opens the app's location settings for it.
     */
    private fun requestAlways(result: MethodChannel.Result) {
        val now = permission(activity)
        when {
            now == "servicesOff" -> {
                activity.startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
                result.success(now)
            }
            now == "always" -> result.success(now)
            pendingPermission != null -> result.success(now)
            now == "denied" -> {
                pendingPermission = result
                val asked = mutableListOf(
                    Manifest.permission.ACCESS_FINE_LOCATION,
                    Manifest.permission.ACCESS_COARSE_LOCATION,
                )
                if (Build.VERSION.SDK_INT == Build.VERSION_CODES.Q)
                    asked += Manifest.permission.ACCESS_BACKGROUND_LOCATION
                ActivityCompat.requestPermissions(activity, asked.toTypedArray(), REQUEST_CODE)
            }
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q -> {
                pendingPermission = result
                ActivityCompat.requestPermissions(
                    activity,
                    arrayOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION),
                    REQUEST_CODE,
                )
            }
            else -> result.success(now)
        }
    }

    /** From MainActivity.onRequestPermissionsResult; true when it was this plugin's request. */
    fun onPermissionResult(requestCode: Int): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val waiting = pendingPermission ?: return true
        pendingPermission = null
        val now = permission(activity)
        // Granted while in use only, on Android 11+: the second step asks for «all the time».
        if (now == "whileInUse" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            pendingPermission = waiting
            ActivityCompat.requestPermissions(
                activity,
                arrayOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION),
                REQUEST_CODE + 1,
            )
            return true
        }
        waiting.success(now)
        return true
    }

    /** The answer to the second step on Android 11+. */
    fun onBackgroundResult(requestCode: Int): Boolean {
        if (requestCode != REQUEST_CODE + 1) return false
        pendingPermission?.success(permission(activity))
        pendingPermission = null
        return true
    }

    companion object {
        const val REQUEST_CODE = 4107

        /** The circles the Dart side sent: `[{id, lat, lng, radiusM}]`; empty from an older server. */
        fun sites(raw: List<Any?>?): List<WatchSite> = raw.orEmpty().mapNotNull { item ->
            val site = item as? Map<*, *> ?: return@mapNotNull null
            WatchSite(
                id = (site["id"] as? String)?.ifEmpty { null } ?: return@mapNotNull null,
                lat = (site["lat"] as? Number)?.toDouble() ?: return@mapNotNull null,
                lng = (site["lng"] as? Number)?.toDouble() ?: return@mapNotNull null,
                radiusM = (site["radiusM"] as? Number)?.toInt()?.takeIf { it > 0 } ?: return@mapNotNull null,
            )
        }

        fun permission(context: Context): String {
            val manager = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
            if (!LocationManagerCompat.isLocationEnabled(manager)) return "servicesOff"
            fun granted(p: String) =
                ContextCompat.checkSelfPermission(context, p) == PackageManager.PERMISSION_GRANTED
            if (!granted(Manifest.permission.ACCESS_FINE_LOCATION)) return "denied"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                !granted(Manifest.permission.ACCESS_BACKGROUND_LOCATION)
            ) return "whileInUse"
            return "always"
        }
    }
}
