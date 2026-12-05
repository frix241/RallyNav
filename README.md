<p align="center">
  <img src="assets/brand/rallynav-startup.svg" alt="RallyNav" width="208">
</p>

<h1 align="center">RallyNav</h1>

<p align="center">Open-source GPS navigation for Android with rally-style co-driver calls.</p>

<p align="center">
  <a href="#get-the-preview-apk">Download APK</a> ·
  <a href="flutter_app/README.md">Build from source</a> ·
  <a href="LICENSE">Apache-2.0</a> ·
  <a href="#español">Español</a>
</p>

## What RallyNav does

RallyNav reads the shape of the road to generate pace notes. It combines those notes with regular turn-by-turn directions, so you can hear what kind of bend is coming as well as where to turn.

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

Copy the `.apk` to your device and open it. This is a test build signed with a debug key, not a Play Store release.

## Contribute

- [Report a bug or suggest a feature](https://github.com/frix241/RallyNav/issues). For navigation reports, share sample coordinates or GPX files that do not reveal private locations.
- [Browse the app](flutter_app/lib), the [route and pace-note engine](core), or the [Android audio integration](platform/audio) before opening a pull request.

## Data and licensing

Route requests send coordinates to the public [OSRM](https://project-osrm.org/) server. Map tiles and fonts come from [OpenFreeMap](https://openfreemap.org/). Place search, speech recognition, and text-to-speech use Android services; offline availability depends on the device and provider. Trip history is stored on the device.

Original code and assets are under [Apache-2.0](LICENSE). See the [third-party notices](THIRD_PARTY_NOTICES.md) for vehicle renders, icons, and map attribution.

---

## Español

Navegación GPS de código abierto para Android con notas de copiloto al estilo rally. RallyNav analiza la forma de la carretera para avisarte de las curvas que vienen, además de darte las indicaciones habituales de giro.

**[Descargar APK](#descargar-el-apk-de-prueba)** · [Compilar desde el código](flutter_app/README.md#español) · [Licencia Apache-2.0](LICENSE)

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

### Contribuciones

Abre un [issue](https://github.com/frix241/RallyNav/issues) para reportar un problema o proponer una mejora. Si compartes un GPX o coordenadas, usa datos de ejemplo que no revelen ubicaciones privadas. La [guía de Android](flutter_app/README.md#español) explica cómo compilar y ejecutar las pruebas.

### Datos y licencias

Las solicitudes de ruta envían coordenadas al servidor público de [OSRM](https://project-osrm.org/). Las teselas y fuentes del mapa vienen de [OpenFreeMap](https://openfreemap.org/). La búsqueda de lugares, el reconocimiento de voz y la lectura de indicaciones usan servicios de Android; su disponibilidad sin conexión depende del dispositivo y del proveedor. El historial de viajes se guarda en el dispositivo.

El código y los recursos originales están bajo [Apache-2.0](LICENSE). Los modelos de vehículos, iconos y mapas tienen sus propios [créditos y condiciones](THIRD_PARTY_NOTICES.md#español).
