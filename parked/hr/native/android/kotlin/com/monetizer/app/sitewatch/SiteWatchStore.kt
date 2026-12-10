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
        /** Every circle to watch, the punch site first; never empty. */
        val sites: List<WatchSite>,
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
            .putString("sites", sitesJson(config.sites))
            .remove("lastInside")
            .remove("lastLocationOn")
            .putString("queue", "[]")
            .apply()
    }

    fun config(): Config? {
        val id = prefs.getString("watchId", null) ?: return null
        val lat = prefs.getString("lat", null)?.toDoubleOrNull() ?: return null
        val lng = prefs.getString("lng", null)?.toDoubleOrNull() ?: return null
        val radiusM = prefs.getInt("radiusM", 150)
        return Config(
            baseUrl = prefs.getString("baseUrl", null) ?: return null,
            watchId = id,
            token = prefs.getString("token", null) ?: return null,
            lat = lat,
            lng = lng,
            radiusM = radiusM,
            heartbeatMin = prefs.getInt("heartbeatMin", 10).coerceAtLeast(5),
            locationName = prefs.getString("locationName", "") ?: "",
            // A watch saved before location sets, or sent by an older server: its single circle.
            sites = sites(prefs.getString("sites", null)).ifEmpty { listOf(WatchSite(null, lat, lng, radiusM)) },
        )
    }

    private fun sitesJson(sites: List<WatchSite>): String {
        val all = JSONArray()
        for (site in sites) {
            if (site.id == null) continue
            all.put(
                JSONObject()
                    .put("id", site.id)
                    .put("lat", site.lat)
                    .put("lng", site.lng)
                    .put("radiusM", site.radiusM),
            )
        }
        return all.toString()
    }

    private fun sites(json: String?): List<WatchSite> {
        if (json == null) return emptyList()
        val all = runCatching { JSONArray(json) }.getOrNull() ?: return emptyList()
        return (0 until all.length()).mapNotNull { i ->
            val site = all.optJSONObject(i) ?: return@mapNotNull null
            WatchSite(
                id = site.optString("id").ifEmpty { return@mapNotNull null },
                lat = site.optDouble("lat").takeUnless { it.isNaN() } ?: return@mapNotNull null,
                lng = site.optDouble("lng").takeUnless { it.isNaN() } ?: return@mapNotNull null,
                radiusM = site.optInt("radiusM").takeIf { it > 0 } ?: return@mapNotNull null,
            )
        }
    }

    fun clear() = prefs.edit().clear().apply()

    /** The last decisive reading: inside any circle or not; null before the first. */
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
