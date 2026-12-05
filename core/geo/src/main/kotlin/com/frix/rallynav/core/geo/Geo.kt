package com.frix.rallynav.core.geo

object Geo {
    const val R = 6_371_008.8   // radio medio de la Tierra (m)

    fun dist(a: LatLon, b: LatLon): Double {
        val dy = Math.toRadians(b.lat - a.lat)
        val dx = Math.toRadians(b.lon - a.lon) * Math.cos(Math.toRadians((a.lat + b.lat) / 2))
        return R * Math.hypot(dx, dy)
    }

    /** Rumbo en radianes: 0 = norte, crece en sentido horario. */
    fun bearing(a: LatLon, b: LatLon): Double {
        val dy = Math.toRadians(b.lat - a.lat)
        val dx = Math.toRadians(b.lon - a.lon) * Math.cos(Math.toRadians((a.lat + b.lat) / 2))
        return Math.atan2(dx, dy)
    }

    fun wrapPi(a: Double): Double {
        var x = a
        while (x > Math.PI) x -= 2 * Math.PI
        while (x < -Math.PI) x += 2 * Math.PI
        return x
    }
}