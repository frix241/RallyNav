# Android build guide

[Project README](../README.md) · [Español](#español)

## Prerequisites

- Flutter 3.47 with Dart 3.14 (see [`pubspec.yaml`](pubspec.yaml)).
- JDK 21 and Android SDK Platform 36.
- For installation, an emulator or a device with Android 7.0 or newer.

## Build and install

From the root of the clone:

```bash
cd flutter_app
flutter pub get
flutter build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

The APK is signed for testing. To try RallyNav without building it, download the preview APK from [GitHub Releases](https://github.com/frix241/RallyNav/releases).

## Run the checks

From `flutter_app/`, after installing the dependencies:

```bash
flutter analyze
flutter test
```

If the co-driver is silent, check that the Android text-to-speech engine has a voice for the selected language.

---

## Español

### Requisitos

- Flutter 3.47 con Dart 3.14 (ver [`pubspec.yaml`](pubspec.yaml)).
- JDK 21 y Android SDK Platform 36.
- Para instalar, un emulador o dispositivo con Android 7.0 o posterior.

### Compilar y probar

Ejecuta los [comandos de compilación](#build-and-install) desde la raíz de la copia del repositorio y los [comandos de verificación](#run-the-checks) desde `flutter_app/`.

El APK usa una firma de prueba. Si prefieres probar RallyNav sin compilarlo, descarga el APK en [GitHub Releases](https://github.com/frix241/RallyNav/releases).

Si no se escucha al copiloto, comprueba que el motor de texto a voz de Android tenga una voz para el idioma elegido.
