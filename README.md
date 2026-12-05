<p align="center">
  <img src="assets/brand/rallynav-startup.svg" alt="RallyNav" width="208">
</p>

<h1 align="center">RallyNav</h1>

<p align="center">Open-source GPS navigation for Android with rally-style co-driver calls.</p>

<p align="center">
  <a href="#get-the-preview-apk">Download APK</a> ·
  <a href="flutter_app/README.md">Build from source</a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="LICENSE">Apache-2.0</a> ·
  <a href="#español">Español</a>
</p>

RallyNav combines turn-by-turn GPS directions with rally-style pace notes. It reads the shape of the road to call out upcoming bends, not just the next turn.

## Screenshots

The default map screen and the 3D vehicle picker, captured from the Android preview.

<p align="center">
  <img src="docs/screenshots/home-screen.webp" width="280" alt="RallyNav home screen with the map and origin and destination controls, before choosing a route">
  <img src="docs/screenshots/garage.webp" width="280" alt="RallyNav garage for choosing the vehicle marker">
</p>

## What you can do

- **Co-driver:** spoken directions and on-screen maneuver cards.
- **Plan and revisit:** choose a start and destination, import a GPX route, or reopen a saved route offline.
- **Map and driving tools:** download map areas in advance, choose a vehicle marker, review trip history, and control local music.
- **Languages:** English and Spanish.

## Get started

1. [Download the preview APK](#get-the-preview-apk) and install it on Android 7.0 or newer.
2. Choose a start and destination, or import a GPX file.
3. Start navigation to see maneuver cards and hear the co-driver.

To build, test, or install with `adb`, follow the [Android build guide](flutter_app/README.md).

### Get the preview APK

Download the universal APK directly from [GitHub Releases](https://github.com/frix241/RallyNav/releases/tag/v1.0.0-preview.1), or pull the same APK from [GitHub Packages](https://github.com/frix241/RallyNav/pkgs/container/rallynav) with [ORAS](https://oras.land/docs/installation/):

```bash
oras pull ghcr.io/frix241/rallynav:1.0.0-preview.1
sha256sum -c RallyNav-1.0.0-preview.1.apk.sha256
```

Open the downloaded `.apk` on your Android device to install it.

> [!NOTE]
> The preview uses an Android debug key. It is not a Play Store release.

## Development

Start with the [Android build guide](flutter_app/README.md). For navigation reports, [open an issue](https://github.com/frix241/RallyNav/issues) with example coordinates or a GPX file that does not reveal private locations.

## Map data and privacy

Route requests send coordinates to the public [OSRM](https://project-osrm.org/) server. Map tiles and fonts come from [OpenFreeMap](https://openfreemap.org/). Place search, speech recognition, and text-to-speech use Android services; offline availability depends on the device and provider. Trip history is stored on the device.

See the [third-party notices](THIRD_PARTY_NOTICES.md) for map attribution, vehicle renders, and icons.

---

## Español

Navegación GPS de código abierto para Android con notas de copiloto al estilo rally. RallyNav analiza la forma de la carretera para avisarte de las curvas que vienen, además de darte las indicaciones habituales de giro.

**[Descargar APK](#descargar-el-apk-de-prueba)** · [Capturas](#screenshots) · [Compilar desde el código](flutter_app/README.md#español) · [Licencia Apache-2.0](LICENSE)

### Qué incluye

- **Copiloto:** indicaciones de voz y tarjetas de maniobras.
- **Rutas:** selecciona origen y destino, importa un GPX o vuelve a abrir una ruta guardada sin conexión.
- **Mapa y conducción:** descarga áreas del mapa, elige tu marcador de vehículo, revisa el historial y controla la música local.
- **Idiomas:** inglés y español.

### Cómo empezar

1. [Descarga el APK de prueba](#descargar-el-apk-de-prueba) e instálalo en Android 7.0 o posterior.
2. Elige un origen y un destino, o importa un GPX.
3. Inicia la navegación para ver las maniobras y escuchar al copiloto.

### Descargar el APK de prueba

Descarga el APK universal directamente desde [GitHub Releases](https://github.com/frix241/RallyNav/releases/tag/v1.0.0-preview.1) o usa los [comandos de descarga y verificación](#get-the-preview-apk) para obtener el mismo archivo desde [GitHub Packages](https://github.com/frix241/RallyNav/pkgs/container/rallynav). Copia el `.apk` a tu dispositivo y ábrelo. Es una compilación de prueba con firma de depuración, no una versión de Play Store.

### Desarrollo

La [guía de Android](flutter_app/README.md#español) explica cómo compilar y ejecutar las pruebas. Si [reportas un problema](https://github.com/frix241/RallyNav/issues), usa coordenadas o archivos GPX de ejemplo que no revelen ubicaciones privadas.

### Datos del mapa y privacidad

Las solicitudes de ruta envían coordenadas al servidor público de [OSRM](https://project-osrm.org/). Las teselas y fuentes del mapa vienen de [OpenFreeMap](https://openfreemap.org/). La búsqueda de lugares, el reconocimiento de voz y la lectura de indicaciones usan servicios de Android; su disponibilidad sin conexión depende del dispositivo y del proveedor. El historial de viajes se guarda en el dispositivo.

Consulta los [créditos de terceros](THIRD_PARTY_NOTICES.md#español) para los mapas, modelos de vehículos e iconos.
