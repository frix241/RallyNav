package com.frix.rallynav.core.geo

data class LatLon(val lat: Double, val lon: Double)

/** Punto de la ruta remuestreada. s = distancia acumulada desde el inicio (m). */
data class RoutePoint(val pos: LatLon, val s: Double)