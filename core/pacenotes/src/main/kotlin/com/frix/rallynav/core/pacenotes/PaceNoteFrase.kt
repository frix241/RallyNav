package com.frix.rallynav.core.pacenotes

/**
 * Composición de frases de texto para notas de pace.
 * Genera texto legible para TTS según tipo de nota y flags. El estilo `DIRT`
 * imita la locución completa de **DiRT Rally 2.0**: curva + modificadores +
 * "mantén/no cortés/a ciegas" + distancia de enlace + la siguiente nota.
 */
object PaceNoteFrase {

    /**
     * Genera frase para voz a partir de una PaceNote.
     * [next] se usa sólo en el estilo [PhraseStyle.DIRT] para encadenar
     * ("¡50! Izquierda 3, cuidado").
     */
    fun compose(note: PaceNote, style: PhraseStyle = PhraseStyle.NORMAL, next: PaceNote? = null): String =
        when (style) {
            PhraseStyle.SHORT -> composeShort(note)
            PhraseStyle.NORMAL -> composeNormal(note)
            PhraseStyle.DETAILED -> composeDetailed(note)
            PhraseStyle.DIRT -> composeDirt(note, next)
        }

    private fun composeShort(note: PaceNote): String {
        val value = extractValue(note)
        return when (note.kind) {
            NoteKind.CURVE -> "${directionText(value)} $value"
            NoteKind.HAIRPIN -> if (kotlin.math.abs(value) >= 180) "U" else "${directionText(value)} $value"
            NoteKind.SQUARE -> "Cuadra ${directionText(value)}"
            NoteKind.JUNCTION -> "Encrucijada"
            NoteKind.ROUNDABOUT -> "Rotonda"
            NoteKind.STRAIGHT -> "Recto"
        }
    }

    private fun composeNormal(note: PaceNote): String {
        val flagsText = if (note.flags.isNotEmpty()) " ${formatFlags(note.flags)}" else ""
        val value = extractValue(note)
        return when (note.kind) {
            NoteKind.CURVE -> "Curva ${directionText(value)} $value$flagsText"
            NoteKind.HAIRPIN -> if (kotlin.math.abs(value) >= 180) "Horquilla vuelta completa$flagsText" else "Horquilla ${directionText(value)} $value$flagsText"
            NoteKind.SQUARE -> "Cuadrada ${directionText(value)}$flagsText"
            NoteKind.JUNCTION -> "Cruce$flagsText"
            NoteKind.ROUNDABOUT -> "Rotonda$flagsText"
            NoteKind.STRAIGHT -> "Recto$flagsText"
        }
    }

    private fun composeDetailed(note: PaceNote): String {
        val base = composeNormal(note)
        val distM = note.sEnd - note.sStart
        return if (distM > 0) "$base a ${distM.toInt()} metros" else base
    }

    /**
     * Locución estilo DiRT Rally 2.0, en español y tan completa como salga:
     * «Derecha 3, cierra, mantén izquierda, no cortés. ¡50! Izquierda 2,
     * cuidado». Los números sueltos cantan la distancia hasta la próxima nota,
     * igual que en el juego.
     */
    private fun composeDirt(note: PaceNote, next: PaceNote?): String = buildString {
        // 1) La curva principal.
        when (note.kind) {
            NoteKind.STRAIGHT -> append("Recta")
            NoteKind.HAIRPIN -> append("Horquilla ${dirWord(note.corners.firstOrNull()?.dir)}")
            NoteKind.SQUARE -> append("Cuadrada ${dirWord(note.corners.firstOrNull()?.dir)}")
            NoteKind.JUNCTION -> {
                val dir = note.corners.firstOrNull()?.dir
                if (dir == null) append("Cruce") else append("Cruce ${dirWord(dir)}")
            }
            NoteKind.ROUNDABOUT -> append("Rotonda")
            NoteKind.CURVE -> {
                val dir = note.corners.minByOrNull { it.minRadiusM }?.dir
                append("${firstUpper(dirWord(dir))} ${note.severity ?: 4}")
            }
        }

        // 2) Modificadores en orden de importancia.
        val mods = note.flags.sortedBy { dirtFlagOrder(it) }.joinToString(", ") { flagToText(it) }
        if (mods.isNotBlank()) append(", $mods")

        // 3) Velocidad objetivo en curvas lentas (como el número del juego).
        val sev = note.severity
        val kmh = note.designSpeedMps?.let { (it * 3.6).toInt() / 10 * 10 }
        if (sev != null && sev <= 2 && kmh != null && kmh >= 10) append(", a unos $kmh")

        // 4) Distancia hasta la siguiente nota + la siguiente nota encadenada.
        val gap = note.gapToNextM
        when {
            gap != null && gap <= 80.0 -> {
                append(". ¡${gap.toInt()}!")
                dirtNextLabel(next)?.let { append(" $it") }
            }
            gap != null -> {
                append(", ¡a ${gap.toInt()}!")
                dirtNextLabel(next)?.let { append(" $it") }
            }
            next != null -> dirtNextLabel(next)?.let { append(". Enlaza con $it") }
            else -> append(". ¡Final de la nota!")
        }
    }

    private fun dirtNextLabel(next: PaceNote?): String? = when (next?.kind) {
        null -> null
        NoteKind.STRAIGHT -> "recta"
        NoteKind.HAIRPIN -> "horquilla ${dirWord(next.corners.firstOrNull()?.dir)}"
        NoteKind.SQUARE -> "cuadrada ${dirWord(next.corners.firstOrNull()?.dir)}"
        NoteKind.JUNCTION -> "cruce"
        NoteKind.ROUNDABOUT -> "rotonda"
        NoteKind.CURVE -> {
            val dir = next.corners.minByOrNull { it.minRadiusM }?.dir
            val warn = if (Flag.CAUTION in next.flags || Flag.BLIND in next.flags) ", cuidado" else ""
            "${firstUpper(dirWord(dir))} ${next.severity ?: 4}$warn"
        }
    }

    private fun dirWord(dir: Dir?): String = when (dir) {
        Dir.RIGHT -> "derecha"
        Dir.LEFT -> "izquierda"
        null -> "curva"
    }

    private fun firstUpper(s: String): String = s.replaceFirstChar { it.uppercaseChar() }

    private fun extractValue(note: PaceNote): Int {
        // Use severity or average angle/sign from corners
        note.severity?.let { return it }
        if (note.corners.isNotEmpty()) {
            val avgAngle = note.corners.map { it.angleDeg }.average()
            val dirSign = if (note.corners.firstOrNull()?.dir == Dir.RIGHT) 1.0 else -1.0
            val result = (avgAngle * dirSign / 10.0).coerceIn(-6.0, 6.0).toInt()
            return if (result == 0 && avgAngle > 0) 1 else result
        }
        return 1
    }

    private fun directionText(value: Int): String {
        return if (value >= 0) "derecha" else "izquierda"
    }

    /** Prioridad al cantar modificadores: primero lo que exige más atención. */
    private fun dirtFlagOrder(flag: Flag): Int = when (flag) {
        Flag.CAUTION -> 0
        Flag.BLIND -> 1
        Flag.DONTCUT -> 2
        Flag.TIGHTENS -> 3
        Flag.LONG -> 4
        Flag.OPENS -> 5
        Flag.SHORT -> 6
        Flag.KEEP_LEFT -> 7
        Flag.KEEP_RIGHT -> 8
    }

    private fun formatFlags(flags: Set<Flag>): String =
        flags.sortedBy { dirtFlagOrder(it) }.joinToString(" ") { flagToText(it) }

    private fun flagToText(flag: Flag): String = when (flag) {
        Flag.CAUTION -> "cuidado"
        Flag.TIGHTENS -> "cierra"
        Flag.OPENS -> "abre"
        Flag.LONG -> "larga"
        Flag.SHORT -> "corta"
        Flag.DONTCUT -> "no cortés"
        Flag.KEEP_LEFT -> "mantén la izquierda"
        Flag.KEEP_RIGHT -> "mantén la derecha"
        Flag.BLIND -> "a ciegas"
    }
}

enum class PhraseStyle {
    SHORT,
    NORMAL,
    DETAILED,

    /** Locución completa estilo DiRT Rally 2.0 con la nota siguiente encadenada. */
    DIRT,
}
