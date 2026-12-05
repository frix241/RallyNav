package com.frix.rallynav.core.pacenotes

import com.frix.rallynav.core.geo.LatLon
import com.frix.rallynav.core.geo.RoutePoint
import kotlin.math.abs
import kotlin.math.sign

/**
 * Segmentación con histéresis (plan 8.6) sobre la serie de curvatura kappa.
 * Una curva empieza cuando |kappa| >= kOn y sigue abierta mientras |kappa| >= kOff,
 * o hasta que aparece una opuesta fuerte (curva en S) o [GenConfig.quietGapM] metros de calma.
 * Devuelve pares de índices inicio..fin (inclusive) sobre kappa, no solapados y en orden.
 */
fun segmentCornerRanges(
    pts: List<RoutePoint>,
    kappa: DoubleArray,
    cfg: GenConfig,
): List<Pair<Int, Int>> {
    val ranges = mutableListOf<Pair<Int, Int>>()
    val n = kappa.size
    var i = 0
    while (i < n) {
        if (abs(kappa[i]) < cfg.kOn) {
            i++
            continue
        }
        val sgn = sign(kappa[i])
        val start = i
        var last = i
        var j = i + 1
        while (j < n) {
            val k = kappa[j]
            when {
                sign(k) == sgn && abs(k) >= cfg.kOff -> last = j        // sigue dentro de la curva
                sign(k) != sgn && abs(k) >= cfg.kOn -> break           // empieza la opuesta (S)
                pts[j].s - pts[last].s >= cfg.quietGapM -> break       // calma suficiente
            }
            j++
        }
        ranges += start to last
        i = maxOf(j, last + 1)
    }
    return ranges
}

/**
 * Fusión de curvas consecutivas de igual dirección separadas por menos de [GenConfig.mergeGapM]
 * (plan 8.7.1): serían una sola curva compuesta. La dirección se deduce del signo de kappa
 * en el punto de máximo |kappa| de cada rango.
 *
 * [realGapOffsetM] compensa que los extremos de cada rango se extienden sobre la recta
 * vecina (~windowHalfPts * stepM) por la ventana de curvatura: sin compensar, el gap
 * medido entre rangos es menor que el gap geométrico real y se fusionarían curvas
 * que el plan trata como separadas.
 */
fun mergeRanges(
    ranges: List<Pair<Int, Int>>,
    kappa: DoubleArray,
    pts: List<RoutePoint>,
    cfg: GenConfig,
    realGapOffsetM: Double = 0.0,
): List<Pair<Int, Int>> {
    if (ranges.isEmpty()) return ranges

    fun dirOf(r: Pair<Int, Int>): Double {
        var best = 0.0
        var signAtBest = 0.0
        for (i in r.first..r.second) {
            val a = abs(kappa[i])
            if (a > best) {
                best = a
                signAtBest = sign(kappa[i])
            }
        }
        return signAtBest
    }

    val out = mutableListOf(ranges.first())
    for (r in ranges.drop(1)) {
        val prev = out.last()
        val rangeGap = pts[r.first].s - pts[prev.second].s
        val realGap = rangeGap + realGapOffsetM
        if (dirOf(prev) == dirOf(r) && realGap < cfg.mergeGapM) {
            out[out.lastIndex] = prev.first to r.second
        } else {
            out += r
        }
    }
    return out
}

/**
 * Construye la [Corner] a partir del rango de índices [a, b] (plan 8.6, buildCorner),
 * con radios medios de entrada y salida sobre el primer/último tercio del rango.
 */
fun buildCorner(
    pts: List<RoutePoint>,
    kappa: DoubleArray,
    thetaU: DoubleArray,
    a: Int,
    b: Int,
): Corner {
    var kMax = 0.0
    var iMax = a
    for (i in a..b) {
        val ai = abs(kappa[i])
        if (ai > kMax) {
            kMax = ai
            iMax = i
        }
    }
    val third = maxOf(1, (b - a + 1) / 3)
    fun radiusOf(from: Int, to: Int): Double {
        val m = (from..to).map { abs(kappa[it]) }.average()
        return if (m > 1e-6) 1.0 / m else 1e6
    }
    val angle = Math.toDegrees(abs(thetaU[b] - thetaU[a]))
    return Corner(
        startIdx = a,
        endIdx = b,
        startS = pts[a].s,
        endS = pts[b].s,
        dir = if (kappa[iMax] > 0) Dir.RIGHT else Dir.LEFT,
        angleDeg = angle,
        minRadiusM = if (kMax > 1e-6) 1.0 / kMax else 1e6,
        sAtMinRadius = pts[iMax].s,
        entryRadiusM = radiusOf(a, minOf(b, a + third - 1)),
        exitRadiusM = radiusOf(maxOf(a, b - third + 1), b),
    )
}

/**
 * Media móvil uniforme de las posiciones (lat/lon) con semiancho [half] puntos, conservando s.
 * Atenua el ruido blanco del GPS antes del cálculo de rumbos; 0 = desactivado.
 * No toca el primer ni el último punto (s físicos de la ruta intactos).
 */
fun smoothPositions(pts: List<RoutePoint>, half: Int): List<RoutePoint> {
    if (half <= 0 || pts.size < 3) return pts
    val n = pts.size
    val out = ArrayList<RoutePoint>(n)
    for (i in 0 until n) {
        val from = maxOf(0, i - half)
        val to = minOf(n - 1, i + half)
        var lat = 0.0
        var lon = 0.0
        for (j in from..to) {
            lat += pts[j].pos.lat
            lon += pts[j].pos.lon
        }
        val cnt = (to - from + 1).toDouble()
        out += RoutePoint(LatLon(lat / cnt, lon / cnt), pts[i].s)
    }
    return out
}
