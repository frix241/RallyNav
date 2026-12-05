package com.frix.rallynav_flutter

import android.app.Activity
import android.content.Intent
import android.speech.tts.TextToSpeech
import android.speech.RecognizerIntent
import android.view.WindowManager
import android.util.Xml
import org.xmlpull.v1.XmlPullParser
import org.json.JSONObject
import com.frix.rallynav.core.geo.LatLon
import com.frix.rallynav.core.pacenotes.NoteKind
import com.frix.rallynav.core.pacenotes.PaceNoteFrase
import com.frix.rallynav.core.pacenotes.PaceNoteGenerator
import com.frix.rallynav.core.pacenotes.PhraseStyle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val routeNotification by lazy { RouteNotification(this) }
    private var trips: TripPlatform? = null
    private val searchWorker = Executors.newSingleThreadExecutor()
    private val routeWorker = Executors.newSingleThreadExecutor()
    private var voice: TextToSpeech? = null
    private var spanishReady = false
    private var commandResult: MethodChannel.Result? = null
    private var gpxResult: MethodChannel.Result? = null
    private val libraryNames by lazy { getSharedPreferences("route_names", MODE_PRIVATE) }
    private val libraryRoutes by lazy { getSharedPreferences("route_library", MODE_PRIVATE) }
    private val routeFiles by lazy { getSharedPreferences("flutter_routes", MODE_PRIVATE) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(MusicPlugin())
        trips = TripPlatform(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rallynav/navigation")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "paceNotes" -> {
                        val coordinates = call.arguments as? List<*>
                        if (coordinates == null || coordinates.size !in 2..100_000) {
                            result.error("geometry", "La ruta no se puede procesar.", null)
                            return@setMethodCallHandler
                        }
                        routeWorker.execute {
                            try {
                                val points = coordinates.map { entry ->
                                    val point = entry as List<*>
                                    LatLon((point[0] as Number).toDouble(), (point[1] as Number).toDouble())
                                }
                                val voiceStyle = runCatching {
                                    PhraseStyle.valueOf(voicePreferences()?.optString("voiceStyle", "DIRT") ?: "DIRT")
                                }.getOrDefault(PhraseStyle.DIRT)
                                val prepared = PaceNoteGenerator.generate(points)
                                val notes = prepared.notes.filter { it.kind != NoteKind.STRAIGHT }.map { note ->
                                    mapOf(
                                        "distance" to note.sStart,
                                        "instruction" to PaceNoteFrase.compose(note, voiceStyle),
                                        "severity" to note.severity,
                                    )
                                }
                                runOnUiThread { result.success(mapOf("length" to prepared.totalLengthM, "notes" to notes)) }
                            } catch (error: Exception) {
                                runOnUiThread { result.error("notes", "No se pudieron generar las notas.", null) }
                            }
                        }
                    }
                    "mapStorage" -> result.success(noBackupFilesDir.absolutePath)
                    "routeKeepAwake" -> {
                        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                        result.success(null)
                    }
                    "recognizeCommand" -> {
                        if (commandResult != null) {
                            result.error("busy", null, null)
                            return@setMethodCallHandler
                        }
                        val recognition = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, call.argument<String>("locale"))
                            .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
                            .putExtra(RecognizerIntent.EXTRA_PROMPT, call.argument<String>("prompt"))
                        try {
                            commandResult = result
                            startActivityForResult(recognition, 6037)
                        } catch (_: android.content.ActivityNotFoundException) {
                            commandResult = null
                            result.error("voice_unavailable", null, null)
                        }
                    }
                    "routeNotificationPermission" -> {
                        routeNotification.permission()
                        result.success(null)
                    }
                    "routeNotification" -> {
                        routeNotification.update(call.argument<String>("title"), call.argument<String>("detail"))
                        result.success(null)
                    }
                    "findPlaces" -> findPlaces(call.argument<String>("query"), result)
                    "preferences" -> result.success(routeFiles.getString("preferences", null))
                    "savePreferences" -> {
                        routeFiles.edit().putString("preferences", call.arguments as String).apply()
                        result.success(null)
                    }
                    "libraryList" -> result.success(libraryNames.all.entries.sortedByDescending { it.key }
                        .map { mapOf("id" to it.key, "name" to it.value) })
                    "librarySave" -> {
                        val id = "${System.currentTimeMillis()}-${java.util.UUID.randomUUID()}"
                        val route = call.argument<String>("route")
                        val name = call.argument<String>("name")
                        if (route == null || name.isNullOrBlank()) {
                            result.error("library", "Ruta inválida.", null)
                        } else {
                            libraryRoutes.edit().putString(id, route).apply()
                            libraryNames.edit().putString(id, name).apply()
                            result.success(null)
                        }
                    }
                    "libraryRead" -> result.success(libraryRoutes.getString(call.arguments as String, null))
                    "libraryRename" -> {
                        val id = call.argument<String>("id")
                        val name = call.argument<String>("name")
                        if (id != null && !name.isNullOrBlank() && libraryNames.contains(id)) {
                            libraryNames.edit().putString(id, name).apply()
                        }
                        result.success(null)
                    }
                    "shareNotes" -> {
                        val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                            .putExtra(Intent.EXTRA_TEXT, call.arguments as String)
                        startActivity(Intent.createChooser(send, "Compartir notas"))
                        result.success(null)
                    }
                    "loadSavedRoute" -> result.success(routeFiles.getString("last_route", null))
                    "saveRoute" -> {
                        val route = call.arguments as? String
                        if (route == null) result.error("route", "Ruta inválida.", null)
                        else {
                            routeFiles.edit().putString("last_route", route).apply()
                            result.success(null)
                        }
                    }
                    "openGpx" -> {
                        if (gpxResult != null) {
                            result.error("gpx_busy", "Ya hay un selector de archivos abierto.", null)
                            return@setMethodCallHandler
                        }
                        val picker = Intent(Intent.ACTION_OPEN_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("*/*")
                        gpxResult = result
                        try {
                            startActivityForResult(picker, PICK_GPX)
                        } catch (_: Exception) {
                            gpxResult = null
                            result.error("gpx_picker", "No se pudo abrir el selector de archivos.", null)
                        }
                    }
                    "enableVoice" -> {
                        if (voice != null) {
                            result.success(spanishReady)
                            return@setMethodCallHandler
                        }
                        voice = TextToSpeech(this) { status ->
                            val language = voice?.setLanguage(Locale.forLanguageTag("es-PE"))
                            spanishReady = status == TextToSpeech.SUCCESS && language != null && language >= 0
                            if (spanishReady) voice?.let { GuidanceMix.attach(this, it) }
                            if (!spanishReady) {
                                voice?.shutdown()
                                voice = null
                            }
                            result.success(spanishReady)
                        }
                    }
                    "speak" -> {
                        val instruction = call.arguments as? String
                        if (spanishReady && instruction != null) {
                            voice?.let {
                                val prefs = voicePreferences()
                                it.setPitch((prefs?.optDouble("voicePitch", 0.82) ?: 0.82).coerceIn(0.70, 1.10).toFloat())
                                it.setSpeechRate((prefs?.optDouble("voiceRate", 0.90) ?: 0.90).coerceIn(0.75, 1.15).toFloat())
                                GuidanceMix.speak(it, instruction, prefs?.optBoolean("duckMusic", true) ?: true)
                            }
                        }
                        result.success(null)
                    }
                    "stopVoice" -> {
                        GuidanceMix.stop(voice)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun voicePreferences(): JSONObject? =
        routeFiles.getString("preferences", null)?.let { runCatching { JSONObject(it) }.getOrNull() }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 6037) {
            commandResult?.success(if (resultCode == Activity.RESULT_OK)
                data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS) else null)
            commandResult = null
            return
        }
        if (requestCode != PICK_GPX) return
        val response = gpxResult ?: return
        gpxResult = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            response.success(null)
            return
        }
        routeWorker.execute {
            try {
                val points = contentResolver.openInputStream(uri)?.use { readGpx(it) }
                    ?: error("No se pudo abrir el archivo.")
                runOnUiThread { response.success(points) }
            } catch (failure: Exception) {
                runOnUiThread { response.error("gpx", failure.message ?: "No se pudo leer el GPX.", null) }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun findPlaces(query: String?, result: MethodChannel.Result) {
        if (query.isNullOrBlank() || query.length > 200) {
            result.error("search_input", "Escribe un lugar de hasta 200 caracteres.", null)
            return
        }
        searchWorker.execute {
            try {
                val places = android.location.Geocoder(applicationContext, Locale.forLanguageTag("es-PE"))
                    .getFromLocationName(query.trim(), 6).orEmpty().filter { it.hasLatitude() && it.hasLongitude() }
                    .map { address -> mapOf(
                        "lat" to address.latitude,
                        "lon" to address.longitude,
                        "label" to (address.getAddressLine(0) ?: address.featureName ?: query),
                    ) }.distinctBy { it["label"] }
                runOnUiThread { result.success(places) }
            } catch (failure: Exception) {
                runOnUiThread { result.error("search_unavailable", "No se pudo buscar. Verifica la conexión o marca el punto en el mapa.", null) }
            }
        }
    }

    private fun readGpx(input: java.io.InputStream): List<List<Double>> {
        val parser = Xml.newPullParser()
        parser.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, true)
        parser.setInput(input, null)
        val segments = mutableListOf<List<List<Double>>>()
        var segment = mutableListOf<List<Double>>()
        var rootChecked = false
        var total = 0
        while (parser.eventType != XmlPullParser.END_DOCUMENT) {
            if (parser.eventType == XmlPullParser.START_TAG) {
                if (!rootChecked) {
                    require(parser.name == "gpx") { "El archivo elegido no es un GPX." }
                    rootChecked = true
                }
                if (parser.name == "trkpt" || parser.name == "rtept") {
                    val lat = parser.getAttributeValue(null, "lat")?.toDoubleOrNull()
                    val lon = parser.getAttributeValue(null, "lon")?.toDoubleOrNull()
                    if (lat != null && lon != null && lat in -90.0..90.0 && lon in -180.0..180.0) {
                        val elevation = readElevation(parser)
                        segment.add(if (elevation == null) listOf(lat, lon) else listOf(lat, lon, elevation))
                        require(++total <= 100_000) { "El GPX contiene más de 100 000 puntos." }
                    }
                }
            } else if (parser.eventType == XmlPullParser.END_TAG && (parser.name == "trkseg" || parser.name == "rte")) {
                if (segment.size >= 2) segments.add(segment)
                segment = mutableListOf()
            }
            parser.next()
        }
        require(segments.size == 1) {
            if (segments.isEmpty()) "El GPX no tiene un tramo con dos puntos válidos."
            else "El GPX contiene varios tramos. Importa un tramo por archivo."
        }
        return segments.single()
    }

    private fun readElevation(parser: XmlPullParser): Double? {
        val pointDepth = parser.depth
        val namespace = parser.namespace
        var elevation: Double? = null
        while (parser.next() != XmlPullParser.END_DOCUMENT) {
            if (parser.eventType == XmlPullParser.END_TAG && parser.depth == pointDepth) break
            if (parser.eventType == XmlPullParser.START_TAG && parser.depth == pointDepth + 1 &&
                parser.name == "ele" && parser.namespace == namespace
            ) {
                elevation = parser.nextText().trim().toDoubleOrNull()?.takeIf { it.isFinite() }
            }
        }
        return elevation
    }

    private companion object {
        const val PICK_GPX = 6034
    }

    override fun onDestroy() {
        routeNotification.update(null, null)
        trips?.close()
        GuidanceMix.stop(voice)
        voice?.shutdown()
        searchWorker.shutdownNow()
        routeWorker.shutdownNow()
        super.onDestroy()
    }
}
