package com.frix.rallynav.core.geo

/**
 * Calcula rumbos entre puntos consecutivos y los desenrolla para evitar saltos de ±2π.
 * @return array con longitud pts.size-1 (θu[j] rumbo desenrollado entre j y j+1)
 */
fun unwrapHeadings(pts: List<RoutePoint>): DoubleArray {
    val n = pts.size - 1
    val th = DoubleArray(n)
    if (n <= 0) return th
    for (j in 0 until n) {
        val raw = Geo.bearing(pts[j].pos, pts[j + 1].pos)
        th[j] = if (j == 0) raw else th[j - 1] + Geo.wrapPi(raw - th[j - 1])
    }
    return th
}

/**
 * Calcula curvatura κ[i] = (θu[i+k] - θu[i-k]) / (s[i+k] - s[i-k]) para cada índice i en thetaU.
 * Signo: positivo = derecha, negativo = izquierda (convención por rumbo desenrollado).
 * @param k semiancho de ventana en puntos (ventana ~ 2k*step metros)
 */
fun curvature(pts: List<RoutePoint>, thetaU: DoubleArray, k: Int = 2): DoubleArray {
    val n = thetaU.size
    val kappa = DoubleArray(n)
    if (k < 0) return kappa
    for (i in k until n - k) {
        val ds = pts[i + k].s - pts[i - k].s
        if (ds > 0.0) {
            kappa[i] = (thetaU[i + k] - thetaU[i - k]) / ds
        } else {
            kappa[i] = 0.0
        }
    }
    return kappa
}