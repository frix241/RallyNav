package com.frix.rallynav.core.pacenotes

import com.frix.rallynav.core.geo.LatLon
import com.frix.rallynav.core.geo.resample

/**
 * Núcleo de generación de pace notes: pipeline limpio (plan 8.11 encadenado + distancias),
 * emisores de PreparedRoute y utilidades de reconstrucción/persistencia (plan 7.2).
 */
object PaceNoteSupport {
    /**
     * Reconstruye un [PreparedRoute] a partir de la geometría cruda guardada (plan 7.2)
     * y las notas ya calculadas. NO recalcula curvatura: las notas provienen del
     * note_set persistido. Vale para pintar/consultar sin regenerar el algoritmo.
     */
    fun rehydrate(raw: List<LatLon>, notes: List<PaceNote>, cfg: GenConfig = GenConfig(), algoVersion: Int = PaceNoteGenerator.ALGO_VERSION): PreparedRoute {
        val pts = smoothPositions(resample(raw, cfg.stepM), cfg.smoothingHalfPts)
        return PreparedRoute(points = pts, notes = notes, totalLengthM = pts.last().s, algoVersion = algoVersion)
    }
}

/**
 * Hash compacto de la configuración de generación (plan 7-2 note_set.cfgHash):
 * parámetros que alteran las notas calculadas. Cambiar cualquiera invalida caché.
 */
fun GenConfig.valueHash(): String =
    listOf(
        stepM, windowHalfPts, smoothingHalfPts, kOn, kOff,
        quietGapM, mergeGapM, minAngleDeg, minLengthM, aLat,
        modifierRatio, longLengthM, longAngleDeg, shortLengthM,
        chainJoinM, chainAndM, maxChained, straightCallM,
        bands.joinToString(separator = ",") { "${it.maxRadiusM}#${it.level}" },
    ).joinToString(separator = "|")
