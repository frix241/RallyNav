# RallyNav for Android

[Español](#español)

### Build and install

Install Flutter 3.47 (Dart 3.14, see `pubspec.yaml`), JDK 21, and Android SDK Platform 36. Run these commands from `flutter_app/`:

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

The APK is debug-signed. Connect an Android 7.0+ device or start an emulator before running `adb install`.

### Navigation

Use GPS or choose a start and destination. After calculating the route, start navigation to see upcoming maneuvers and hear the co-driver. You can also import a GPX file, reopen a saved route offline, or download a map area before driving. Spoken directions require an Android text-to-speech engine with the selected language.

## Español

### Compilar e instalar

Instala Flutter 3.47 (Dart 3.14, ver `pubspec.yaml`), JDK 21 y Android SDK Platform 36. Ejecuta los comandos de [compilación e instalación](#build-and-install) desde `flutter_app/`.

El APK usa la firma de depuración. Conecta un dispositivo con Android 7.0 o superior, o inicia un emulador antes de usar `adb install`.

### Navegación

Usa el GPS o elige un origen y un destino. Tras calcular la ruta, inicia la navegación para ver las próximas maniobras y escuchar al copiloto. También puedes importar un GPX, volver a abrir una ruta guardada sin conexión o descargar un área del mapa antes de conducir. Las indicaciones habladas requieren un motor de texto a voz de Android con el idioma elegido.
