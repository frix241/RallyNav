package com.frix.rallynav.core.geo

fun resample(raw: List<LatLon>, step: Double = 5.0): List<RoutePoint> {
    val out = ArrayList<RoutePoint>()
    out += RoutePoint(raw.first(), 0.0)
    var acc = 0.0
    var nextS = step
    for (i in 1 until raw.size) {
        val a = raw[i - 1]; val b = raw[i]
        val seg = Geo.dist(a, b)
        if (seg == 0.0) continue
        while (nextS <= acc + seg) {
            val t = (nextS - acc) / seg
            out += RoutePoint(
                LatLon(a.lat + (b.lat - a.lat) * t, a.lon + (b.lon - a.lon) * t),
                nextS,
            )
            nextS += step
        }
        acc += seg
    }
    if (out.last().s < acc) out += RoutePoint(raw.last(), acc)
    return out
}