package com.frix.rallynav.core.pacenotes

import com.frix.rallynav.core.geo.LatLon
import com.frix.rallynav.core.geo.RoutePoint
import com.frix.rallynav.core.geo.curvature
import com.frix.rallynav.core.geo.resample
import com.frix.rallynav.core.geo.unwrapHeadings

object PaceNoteGenerator {

    /**
     * Versión del algoritmo. Súbela (y regenera) cada vez que cambie el comportamiento
     * clasificado: invalida las notas cacheadas en Room.
     */
    const val ALGO_VERSION = 2

    /**
     * Pipeline completo de generación de notas (plan, sección 8 y Apéndice A):
     * polilínea cruda -> remuestreo (+ suavizado opcional) -> rumbos desenrollados ->
     * curvatura con ventana -> segmentación con histéresis -> fusión y filtro de ruido ->
     * encadenado con distancias -> List<PaceNote>.
     *
     * Determinista y libre de dependencias de Android. Se ejecuta en Dispatchers.Default.
     */
    fun generate(raw: List<LatLon>, cfg: GenConfig = GenConfig()): PreparedRoute {
        require(raw.size >= 2) { "la ruta necesita al menos 2 puntos" }

        val resampled = resample(raw, cfg.stepM)
        val pts = smoothPositions(resampled, cfg.smoothingHalfPts)
        val thetaU = unwrapHeadings(pts)
        val kappa = curvature(pts, thetaU, cfg.windowHalfPts)

        val candidates = segmentCornerRanges(pts, kappa, cfg)
        val merged = mergeRanges(candidates, kappa, pts, cfg, edgeBiasM(cfg))
        val corners = merged
            .map { buildCorner(pts, kappa, thetaU, it.first, it.second) }
            .filter { cornerIsRelevant(it, cfg) }

        val notes = chainNotes(corners, cfg)
        return PreparedRoute(
            points = pts,
            notes = notes,
            totalLengthM = pts.last().s,
            algoVersion = ALGO_VERSION,
        )
    }

    /**
     * Los startS/endS de cada Corner se extienden sobre las rectas vecinas (la ventana de
     * curvatura alcanza el tramo recto adyacente): al medir el gap geométrico entre curvas
     * sumamos una compensación (2 x windowHalfPts x stepM) para que los encadenados y
     * distancias reflejen la recta real entre curvas, no laTouchableOpacity medida entre rangos.
     */
    internal fun edgeBiasM(cfg: GenConfig): Double = 2 * cfg.windowHalfPts * cfg.stepM

    /** Encadenado y distancias (plan 8.11): gaps (compensados) <= chainAndM => misma nota. */
    private fun chainNotes(corners: List<Corner>, cfg: GenConfig): List<PaceNote> {
        if (corners.isEmpty()) return emptyList()

        val bias = edgeBiasM(cfg)

        fun realGap(a: Corner, b: Corner): Double = b.startS - a.endS + bias

        val notes = mutableListOf<PaceNote>()
        var nextId = 0

        // Recta inicial: la primera curva se detecta unos metros antes de la geométrica;
        // sumamos Config.windowHalfPts x stepM como corrección a la distancia al origen.
        val startBias = cfg.windowHalfPts * cfg.stepM
        if (corners.first().startS + startBias >= cfg.straightCallM) {
            notes += PaceNote(
                id = nextId++,
                kind = NoteKind.STRAIGHT,
                sStart = 0.0,
                sEnd = corners.first().startS,
                corners = emptyList(),
                severity = null,
                flags = emptySet(),
                gapToNextM = roundDistance(corners.first().startS + startBias).toDouble(),
                designSpeedMps = null,
            )
        }

        var prevDesignSpeed: Double? = null
        // Fin de la última curva emitida (para la recta de aproximación y el "mantén").
        var prevEndS: Double? = null
        var i = 0
        while (i < corners.size) {
            val chain = mutableListOf(corners[i])
            i++
            while (i < corners.size && chain.size < cfg.maxChained) {
                if (realGap(chain.last(), corners[i]) <= cfg.chainAndM) {
                    chain += corners[i]
                    i++
                } else {
                    break
                }
            }

            val gapToNext: Double? = if (i < corners.size) {
                val g = realGap(chain.last(), corners[i])
                if (g > cfg.chainAndM) roundDistance(g).toDouble() else null
            } else {
                null
            }

            val approachM = prevEndS?.let { chain.first().startS - it + bias } ?: chain.first().startS
            notes += buildNote(nextId++, chain, gapToNext, cfg, prevDesignSpeed, approachM)
            prevDesignSpeed = designSpeedMps(
                chain.minByOrNull { it.minRadiusM }!!.minRadiusM,
                cfg.aLat,
            )
            prevEndS = chain.last().endS
        }
        return notes
    }

    private fun buildNote(
        id: Int,
        chain: List<Corner>,
        gapToNext: Double?,
        cfg: GenConfig,
        prevDesignSpeed: Double?,
        approachM: Double,
    ): PaceNote {
        // Curva principal: la de radio mínimo (la más cerrada) define severidad y modificadores.
        val principal = chain.minByOrNull { it.minRadiusM }!!
        val sev = severity(principal.minRadiusM, cfg.bands)
        val kind = if (chain.size == 1) kindOf(principal) else NoteKind.CURVE
        val geo = designSpeedMps(principal.minRadiusM, cfg.aLat)
        return PaceNote(
            id = id,
            kind = kind,
            sStart = chain.first().startS,
            sEnd = chain.last().endS,
            corners = chain,
            severity = sev,
            flags = flagsFor(principal, sev, cfg, prevDesignSpeed, approachM),
            gapToNextM = gapToNext,
            designSpeedMps = geo,
        )
    }
}
