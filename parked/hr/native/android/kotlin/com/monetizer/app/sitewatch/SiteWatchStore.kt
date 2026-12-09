package com.monetizer.app.sitewatch

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * The running watch and what could not be sent yet. It survives the app being closed and the
 * phone restarting; the punch-out (or the server answering open=false) clears it.
 */
class SiteWatchStore(context: Context) {
    private val prefs = context.getSharedPreferences("site_watch", Context.MODE_PRIVATE)

    data class Config(
        val baseUrl: String,
        val watchId: String,
        val token: String,
        val lat: Double,
        val lng: Double,
        val radiusM: Int,
        val heartbeatMin: Int,
        val locationName: String,
    )

    fun save(config: Config) {
        prefs.edit()
            .putString("baseUrl", config.baseUrl)
            .putString("watchId", config.watchId)
            .putString("token", config.token)
            .putString("lat", config.lat.toString())
            .putString("lng", config.lng.toString())
            .putInt("radiusM", config.radiusM)
            .putInt("heartbeatMin", config.heartbeatMin)
            .putString("locationName", config.locationName)
            .remove("lastInside")
            .remove("lastLocationOn")
            .putString("queue", "[]")
            .apply()
    }

    fun config(): Config? {
        val id = prefs.getString("watchId", null) ?: return null
        return Config(
            baseUrl = prefs.getString("baseUrl", null) ?: return null,
            watchId = id,
            token = prefs.getString("token", null) ?: return null,
            lat = prefs.getString("lat", null)?.toDoubleOrNull() ?: return null,
            lng = prefs.getString("lng", null)?.toDoubleOrNull() ?: return null,
            radiusM = prefs.getInt("radiusM", 150),
            heartbeatMin = prefs.getInt("heartbeatMin", 10).coerceAtLeast(5),
            locationName = prefs.getString("locationName", "") ?: "",
        )
    }

    fun clear() = prefs.edit().clear().apply()

    /** The last decisive reading: inside the circle or not; null before the first. */
    var lastInside: Boolean?
        get() = if (prefs.contains("lastInside")) prefs.getBoolean("lastInside", true) else null
        set(value) {
            if (value == null) prefs.edit().remove("lastInside").apply()
            else prefs.edit().putBoolean("lastInside", value).apply()
        }

    var lastLocationOn: Boolean
        get() = prefs.getBoolean("lastLocationOn", true)
        set(value) = prefs.edit().putBoolean("lastLocationOn", value).apply()

    @Synchronized
    fun enqueue(event: JSONObject) {
        val queue = JSONArray(prefs.getString("queue", "[]"))
        // A phone left offline all day must not grow without end; the oldest go first.
        if (queue.length() >= 200) queue.remove(0)
        queue.put(event)
        prefs.edit().putString("queue", queue.toString()).apply()
    }

    @Synchronized
    fun queued(): JSONArray = JSONArray(prefs.getString("queue", "[]"))

    @Synchronized
    fun dropQueued(count: Int) {
        val queue = JSONArray(prefs.getString("queue", "[]"))
        val rest = JSONArray()
        for (i in count until queue.length()) rest.put(queue.get(i))
        prefs.edit().putString("queue", rest.toString()).apply()
    }
}
