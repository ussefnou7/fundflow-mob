package com.monetizer.app.sitewatch

import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import org.json.JSONArray
import org.json.JSONObject

/**
 * The two reports a phone sends from the background. They carry the watch's own token, never the
 * user's session. Called off the main thread.
 */
object SiteWatchApi {
    sealed interface Result {
        /** The server answered; [open] false means the watch ended and the phone should stop. */
        data class Answered(val open: Boolean) : Result

        /** The server does not know this watch or token any more. */
        object Rejected : Result

        /** No network, or the server could not be reached. */
        object Offline : Result
    }

    /** ISO-8601 in UTC; java.time is not on every phone this app supports. */
    fun now(): String = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
        .apply { timeZone = TimeZone.getTimeZone("UTC") }
        .format(Date())

    /**
     * [distances] are from each of the watch's circles, empty without a reading. The report keeps
     * the nearest as its single distance, which older servers read, and adds each site's.
     */
    fun heartbeat(
        config: SiteWatchStore.Config,
        locationOn: Boolean,
        distances: List<SiteDistance>,
        accuracyM: Int?,
        mock: Boolean,
    ): Result = post(
        config,
        "heartbeat",
        withSites(
            JSONObject()
                .put("deviceTime", now())
                .put("locationOn", locationOn)
                .put("distanceM", SiteWatchRules.nearest(distances) ?: JSONObject.NULL)
                .put("accuracyM", accuracyM ?: JSONObject.NULL)
                .put("mockLocation", mock),
            distances,
        ),
    )

    fun events(config: SiteWatchStore.Config, events: JSONArray): Result =
        post(config, "events", JSONObject().put("events", events))

    fun event(type: String, distances: List<SiteDistance>, accuracyM: Int?, mock: Boolean): JSONObject = withSites(
        JSONObject()
            .put("eventType", type)
            .put("deviceTime", now())
            .put("distanceM", SiteWatchRules.nearest(distances) ?: JSONObject.NULL)
            .put("accuracyM", accuracyM ?: JSONObject.NULL)
            .put("mockLocation", mock),
        distances,
    )

    /** Adds `sites: [{locationId, distanceM}]` when the watch has site ids; left out otherwise. */
    private fun withSites(body: JSONObject, distances: List<SiteDistance>): JSONObject {
        val reported = SiteWatchRules.reported(distances)
        if (reported.isEmpty()) return body
        val sites = JSONArray()
        for (d in reported) sites.put(JSONObject().put("locationId", d.site.id).put("distanceM", d.distanceM))
        return body.put("sites", sites)
    }

    private fun post(config: SiteWatchStore.Config, what: String, body: JSONObject): Result {
        val url = URL("${config.baseUrl}/api/hr/site-watch/device/${config.watchId}/$what")
        val connection = url.openConnection() as HttpURLConnection
        return try {
            connection.requestMethod = "POST"
            connection.connectTimeout = 15_000
            connection.readTimeout = 20_000
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "application/json")
            connection.setRequestProperty("Accept", "application/json")
            connection.setRequestProperty("X-Site-Watch-Token", config.token)
            connection.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            when (val code = connection.responseCode) {
                in 200..299 -> {
                    val text = connection.inputStream.bufferedReader().use { it.readText() }
                    Result.Answered(JSONObject(text).optBoolean("open", true))
                }
                401, 403, 404 -> Result.Rejected
                // A refused body is a bug on this side; resending it would never pass.
                400 -> Result.Answered(true)
                // Too many requests: kept like an outage, so the reading waits in the queue.
                429 -> Result.Offline
                else -> if (code >= 500) Result.Offline else Result.Answered(true)
            }
        } catch (e: IOException) {
            Result.Offline
        } finally {
            connection.disconnect()
        }
    }
}
