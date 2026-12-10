package com.monetizer.app.sitewatch

/**
 * One circle of the watch, at the radius it is watched at. [id] is the site's location id; it is
 * null only for a watch from a server older than location sets, whose single circle is the whole
 * watch and whose reports carry one distance.
 */
data class WatchSite(val id: String?, val lat: Double, val lng: Double, val radiusM: Int)

/** The phone's distance from one circle's centre. */
data class SiteDistance(val site: WatchSite, val distanceM: Int)

/**
 * What a reading says across the watch's circles. The server applies the same rules: inside while
 * inside any circle, outside only when outside every one, and no answer from a fake reading or one
 * too blurred for the widest circle.
 */
object SiteWatchRules {
    /** The most distances one report carries; the server takes no more. */
    const val MAX_REPORTED = 50

    /** The most circles registered with the system (Android allows 100 geofences per app). */
    const val MAX_GEOFENCES = 100

    /** Inside or outside when the reading can say; null when it cannot. */
    fun decisive(distances: List<SiteDistance>, accuracyM: Int?, mock: Boolean): Boolean? {
        if (mock || distances.isEmpty()) return null
        val widest = distances.maxOf { it.site.radiusM }
        if (accuracyM != null && accuracyM > widest) return null
        return distances.any { it.distanceM <= it.site.radiusM }
    }

    /** The nearest circle's distance: the single distance every report still carries. */
    fun nearest(distances: List<SiteDistance>): Int? = distances.minOfOrNull { it.distanceM }

    /** The distances a report sends per site, nearest first; none for an old single-circle watch. */
    fun reported(distances: List<SiteDistance>): List<SiteDistance> =
        distances.filter { it.site.id != null }.sortedBy { it.distanceM }.take(MAX_REPORTED)
}
