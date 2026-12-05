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

The APK is signed for testing. To try RallyNav without building it, [download the preview APK](../README.md#get-the-preview-apk).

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

El APK usa una firma de prueba. Si prefieres probar RallyNav sin compilarlo, [descarga el APK de prueba](../README.md#descargar-el-apk-de-prueba).

Si no se escucha al copiloto, comprueba que el motor de texto a voz de Android tenga una voz para el idioma elegido.
