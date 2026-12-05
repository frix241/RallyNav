package com.frix.rallynav.core.pacenotes

import kotlin.math.roundToInt

/** Severidad por radio mínimimo según bandas (1 = más cerrada). Fuera de bandas: nivel de la banda más abierta. */
fun severity(minRadius: Double, bands: List<Band> = ROAD_BANDS): Int =
    bands.firstOrNull { minRadius <= it.maxRadiusM }?.level ?: bands.last().level

/** Horquilla (ángulo >= 130 y R <= 25), cuadrada (75..105 grados, <= 20 m, R <= 12) o curva normal (plan 8.8). */
fun kindOf(c: Corner): NoteKind = when {
    c.angleDeg >= 130.0 && c.minRadiusM <= 25.0 -> NoteKind.HAIRPIN
    c.angleDeg in 75.0..105.0 && c.lengthM <= 20.0 && c.minRadiusM <= 12.0 -> NoteKind.SQUARE
    else -> NoteKind.CURVE
}

/** Velocidad cómoda en una curva de radio [radius]: v = sqrt(a_lat * R). */
fun designSpeedMps(radius: Double, aLat: Double = 3.0): Double =
    Math.sqrt(aLat * radius)

/**
 * Filtro de ruido (plan 8.7.2-8.7.3): se descartan curvas con ángulo o longitud por debajo
 * de los mínimos, salvo que sean muy cerradas (severidad <= 3); y se verifica el techo de radio.
 */
fun cornerIsRelevant(c: Corner, cfg: GenConfig): Boolean {
    val sev = severity(c.minRadiusM, cfg.bands)
    val withinGeometry = c.angleDeg >= cfg.minAngleDeg && c.lengthM >= cfg.minLengthM
    val clearlyClosed = sev <= 3
    return (withinGeometry || clearlyClosed) && c.minRadiusM <= cfg.bands.last().maxRadiusM
}

/** Redondeo de distancias para que suenen naturales al cantarlas (plan 8.11). */
fun roundDistance(m: Double): Int = when {
    m < 60.0 -> (m / 10.0).roundToInt() * 10
    m < 200.0 -> (m / 20.0).roundToInt() * 20
    m < 500.0 -> (m / 50.0).roundToInt() * 50
    else -> (m / 100.0).roundToInt() * 100
}

/**
 * Modificadores de la curva principal de una nota (plan 8.9), ampliados con el
 * vocabulario de **DiRT Rally 2.0**: `mantén` (línea exterior), `no cortés` y
 * `a ciegas` (salida invisible desde la entrada).
 *
 * [previousDesignSpeedMps]: velocidad de diseño de la curva anterior en la ruta
 * (null si es la primera; entonces se asume [GenConfig.approachSpeedMps]).
 * [approachM]: metros de recta/curva abierta previos (para colocar el coche).
 */
fun flagsFor(
    principal: Corner,
    severity: Int,
    cfg: GenConfig,
    previousDesignSpeedMps: Double?,
    approachM: Double = 60.0,
): Set<Flag> = buildSet {
    if (principal.exitRadiusM <= principal.entryRadiusM / cfg.modifierRatio) add(Flag.TIGHTENS)
    if (principal.exitRadiusM >= cfg.modifierRatio * principal.entryRadiusM) add(Flag.OPENS)
    if (principal.lengthM >= cfg.longLengthM && principal.angleDeg >= cfg.longAngleDeg) add(Flag.LONG)
    if (principal.lengthM <= cfg.shortLengthM && severity >= 3) add(Flag.SHORT)

    val refSpeed = previousDesignSpeedMps ?: cfg.approachSpeedMps
    val drop = refSpeed - designSpeedMps(principal.minRadiusM, cfg.aLat)
    val dropIsBig = drop > cfg.cautionDropMps
    val tightensAndClosed = Flag.TIGHTENS in this && severity <= 3
    if ((dropIsBig && severity <= 3) || tightensAndClosed) add(Flag.CAUTION)

    // --- DiRT Rally 2.0 ---------------------------------------------------------
    // No recortar el vértice: en curva muy cerrada el ápex cae en el carril
    // contrario (o sobre el bordillo/obstáculo interior).
    val kind = kindOf(principal)
    if (severity <= 2 || principal.angleDeg >= cfg.dontCutAngleDeg ||
        kind == NoteKind.HAIRPIN || kind == NoteKind.SQUARE
    ) {
        add(Flag.DONTCUT)
    }
    // Salida ciega: con radio pequeño y giro grande, desde la entrada no se ve
    // por dónde vuelve la calzada (equivalente geométrico del "over crest").
    if (principal.minRadiusM <= cfg.blindRadiusM && principal.angleDeg >= cfg.blindAngleDeg) {
        add(Flag.BLIND)
    }
    // Mantén el lado exterior de entrada (opuesto al giro) si hay sitio para
    // colocarse: "right 4, keep left" del copiloto del juego.
    if (severity <= 4 && approachM >= cfg.approachKeepM) {
        if (principal.dir == Dir.RIGHT) add(Flag.KEEP_LEFT) else add(Flag.KEEP_RIGHT)
    }
}
