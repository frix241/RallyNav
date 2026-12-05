package com.frix.rallynav.core.geo

/**
 * Codifica una polilínea en formato Google encoded polyline (precision 5 o 6).
 * Inverso de [decodePolyline]; se usa para guardar la ruta cruda en Room (plan 7.2)
 * y poder regenerar notas sin volver a consultar al proveedor.
 */
fun encodePolyline(points: List<LatLon>, precision: Int = 6): String {
    val factor = Math.pow(10.0, precision.toDouble()).toLong()
    var prevLat = 0L
    var prevLon = 0L
    val sb = StringBuilder()
    for (p in points) {
        val lat = Math.round(p.lat * factor)
        val lon = Math.round(p.lon * factor)
        encodeDelta(sb, lat - prevLat)
        encodeDelta(sb, lon - prevLon)
        prevLat = lat
        prevLon = lon
    }
    return sb.toString()
}

private fun encodeDelta(sb: StringBuilder, value: Long) {
    var v = if (value < 0) (value shl 1).inv() else value shl 1
    while (v >= 0x20) {
        sb.append((((v and 0x1f) or 0x20).toInt() + 63).toChar())
        v = v shr 5
    }
    sb.append((v + 63).toInt().toChar())
}
