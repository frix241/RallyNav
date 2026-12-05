# RallyNav

<img src="assets/brand/rallynav-startup.svg" alt="RallyNav logo from the end of the startup animation" width="240">

[Español](#español)

Open-source GPS navigation for Android with rally-style co-driver calls. Curve notes are generated from the route geometry.

- Spoken directions and maneuver cards.
- GPX import and downloadable map areas.
- Trip history, local music controls, and selectable vehicles on the map.
- English and Spanish interface.

### Build and contribute

See the [Flutter app guide](flutter_app/README.md) to build, install, and test the app. Route geometry and pace notes live in `core/`; Android audio integration lives in `platform/audio/`.

Open an issue or a pull request to propose changes. Use sample coordinates or GPX files that do not disclose private locations when reporting navigation problems.

### Services and data

Route requests send coordinates to the public [OSRM](https://project-osrm.org/) server. Map tiles and fonts come from [OpenFreeMap](https://openfreemap.org/). Place search, speech recognition, and spoken directions use Android services; offline availability depends on the device and provider. Trip history stays on the device.

### License

Original code and assets are under [Apache-2.0](LICENSE). See [third-party notices](THIRD_PARTY_NOTICES.md) for separately licensed assets.

## Español

Navegación GPS de código abierto para Android con notas de copiloto al estilo rally. Las notas de curva se calculan a partir de la geometría de la ruta.

- Indicaciones de voz y tarjetas de maniobras.
- Importación de GPX y áreas de mapa descargables.
- Historial de viajes, controles de música local y selección de vehículo para el mapa.
- Interfaz en inglés y español.

### Compilar y contribuir

Consulta [la guía de la app Flutter](flutter_app/README.md#español) para compilar, instalar y ejecutar las pruebas. El generador de notas y la geometría de ruta están en `core/`; la integración de audio Android está en `platform/audio/`.

Abre un issue o un pull request para proponer cambios. En reportes de navegación, usa coordenadas o archivos GPX de ejemplo que no revelen ubicaciones privadas.

### Servicios y datos

Al calcular una ruta, la app envía sus coordenadas al servidor público de [OSRM](https://project-osrm.org/). Las teselas y fuentes del mapa se descargan de [OpenFreeMap](https://openfreemap.org/). La búsqueda de lugares, el reconocimiento de voz y las indicaciones habladas usan servicios de Android; su disponibilidad sin conexión depende del dispositivo y del proveedor. El historial de viajes se guarda en el dispositivo.

### Licencia

El código y los recursos originales están bajo [Apache-2.0](LICENSE). Consulta [los créditos de terceros](THIRD_PARTY_NOTICES.md#español) para los recursos con otras licencias.
