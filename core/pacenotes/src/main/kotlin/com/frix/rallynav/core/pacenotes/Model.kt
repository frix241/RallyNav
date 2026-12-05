package com.frix.rallynav.core.pacenotes

import com.frix.rallynav.core.geo.RoutePoint
import kotlinx.serialization.Serializable

@Serializable
enum class Dir { LEFT, RIGHT }

/**
 * Curva detectada sobre la ruta remuestreada (índices sobre kappa/thetaU).
 * Ángulo en grados (positivo), radio mínimo en metros.
 */
@Serializable
data class Corner(
    val startIdx: Int,
    val endIdx: Int,
    val startS: Double,
    val endS: Double,
    val dir: Dir,
    val angleDeg: Double,        // giro total entre entrada y salida (positivo)
    val minRadiusM: Double,
    val sAtMinRadius: Double,
    val entryRadiusM: Double,    // radio medio en el primer tercio
    val exitRadiusM: Double,     // radio medio en el último tercio
) {
    val lengthM: Double get() = endS - startS
}

@Serializable
enum class NoteKind { CURVE, HAIRPIN, SQUARE, JUNCTION, ROUNDABOUT, STRAIGHT }

/**
 * Modificadores de la nota. Los cinco primeros son del plan 8.9; los cuatro
 * nuevos siguen el vocabulario de notas de **DiRT Rally 2.0**:
 * KEEP_LEFT/KEEP_RIGHT (llegar por ese lado de la calzada), DONTCUT (no
 * recortar el vértice: carril contrario/obstáculo) y BLIND (salida ciega).
 */
@Serializable
enum class Flag { CAUTION, TIGHTENS, OPENS, LONG, SHORT, DONTCUT, KEEP_LEFT, KEEP_RIGHT, BLIND }

/**
 * Nota de ritmo: una curva o una secuencia de curvas encadenadas (máx. [GenConfig.maxChained]).
 * severity: de la curva principal (1 = más cerrada); null si no aplica.
 * gapToNextM: distancia redondeada a la siguiente nota (null si va pegada/encadenada o es la última).
 */
@Serializable
data class PaceNote(
    val id: Int,
    val kind: NoteKind,
    val sStart: Double,              // dónde empieza lo que describe la nota (m)
    val sEnd: Double,
    val corners: List<Corner>,       // 1..n curvas encadenadas
    val severity: Int?,
    val flags: Set<Flag>,
    val gapToNextM: Double?,
    val designSpeedMps: Double?,     // velocidad de diseño de la curva principal
)

data class PreparedRoute(
    val points: List<RoutePoint>,    // remuestreada cada ~stepM metros
    val notes: List<PaceNote>,
    val totalLengthM: Double,
    val algoVersion: Int,
)

/** Banda de severidad: radio máximo de la banda -> nivel (1 = más cerrada). */
data class Band(val maxRadiusM: Double, val level: Int)

/**
 * Escala por defecto: 1 = horquilla (≈15 m), 6 = curva amplia (250 m). Plan 8.8.
 */
val ROAD_BANDS = listOf(
    Band(15.0, 1),
    Band(30.0, 2),
    Band(50.0, 3),
    Band(80.0, 4),
    Band(130.0, 5),
    Band(250.0, 6),
)

/**
 * Configuración de generación de notas (plan 15.1).
 * Todos los umbrales son calibrables; cada cambio de comportamiento incrementa ALGO_VERSION.
 */
data class GenConfig(
    val stepM: Double = 5.0,                 // paso del remuestreo
    val windowHalfPts: Int = 2,              // semiancho de la ventana de curvatura (≈ 20 m)
    val smoothingHalfPts: Int = 5,           // media móvil de posiciones (anti-ruido GPS, ±25 m)
    val kOn: Double = 1.0 / 250.0,           // κ de inicio de curva
    val kOff: Double = 1.0 / 400.0,          // κ de permanencia (histéresis)
    val quietGapM: Double = 15.0,            // calma necesaria para cerrar una curva
    val mergeGapM: Double = 15.0,            // fusión de curvas de igual dirección
    val minAngleDeg: Double = 12.0,          // ángulo mínimo para contar una curva
    val minLengthM: Double = 10.0,           // longitud mínima de una curva
    val bands: List<Band> = ROAD_BANDS,
    val aLat: Double = 3.0,                  // aceleración lateral (m/s²) para velocidad de diseño
    val modifierRatio: Double = 1.6,         // umbral abre/cierra (exit vs entry)
    val longLengthM: Double = 100.0,         // curva larga: longitud
    val longAngleDeg: Double = 60.0,         // curva larga: ángulo
    val shortLengthM: Double = 20.0,         // curva corta: longitud máxima
    val chainJoinM: Double = 8.0,            // gap < esto => "junto"
    val chainAndM: Double = 40.0,            // gap <= esto => encadenada con "y" (misma nota)
    val maxChained: Int = 3,                 // máximo de curvas por nota
    val straightCallM: Double = 150.0,       // mínimo para cantar distancia de recta
    val approachSpeedMps: Double = 25.0,     // velocidad de aproximación asumida antes de la primera curva
    val cautionDropMps: Double = 30.0 / 3.6, // caída de velocidad de diseño que activa CAUTION
    // --- Vocabulario tipo DiRT Rally 2.0 (fase 14) -----------------------------
    val approachKeepM: Double = 40.0,        // recta previa mínima para cantar "mantén"
    val blindRadiusM: Double = 45.0,         // radio por debajo del cual la salida no se ve
    val blindAngleDeg: Double = 90.0,        // y con giro suficiente para taparla
    val dontCutAngleDeg: Double = 100.0,     // giro a partir del cual "no cortés" es obligatorio
) {
    init {
        require(stepM > 0.0) { "stepM debe ser positivo" }
        require(windowHalfPts >= 0) { "windowHalfPts no puede ser negativo" }
        require(smoothingHalfPts >= 0) { "smoothingHalfPts no puede ser negativo" }
        require(chainJoinM <= chainAndM) { "chainJoinM no puede superar chainAndM" }
        require(maxChained >= 1) { "maxChained debe ser al menos 1" }
        require(kOn > 0.0 && kOff <= kOn) { "se exige 0 < kOff <= kOn" }
    }
}
