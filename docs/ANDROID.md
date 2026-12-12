# MOZIKA 8 — Android

Native Kotlin app: Jetpack Compose UI, Media3 ExoPlayer + MediaSessionService,
Coil artwork, OkHttp catalog, JSON file storage, MediaStore downloads.

- Package: `com.mozika8.app`
- versionCode 7 / versionName 1.0.5
- minSdk 23, targetSdk 34

## Build

Environment used here:

```
JAVA_HOME=..\..\android-build\jdk17
ANDROID_HOME=..\..\android-build\sdk
```

Then, from `mozika8/android-native`:

```powershell
.\gradlew.bat :app:assembleRelease :app:bundleRelease
```

Outputs:

- `app\build\outputs\apk\release\app-release.apk` (signed)
- `app\build\outputs\bundle\release\app-release.aab` (Play bundle)

Signing uses `keystore.properties` in the project root (release keystore,
certificate `CN=MOZIKA 8`). Keep that file out of any public repository.

Verify:

```powershell
& "$env:ANDROID_HOME\build-tools\34.0.0\apksigner.bat" verify --print-certs app-release.apk
& "$env:ANDROID_HOME\build-tools\34.0.0\aapt.exe" dump badging app-release.apk
```

Last verified build: `apksigner verify` OK, package `com.mozika8.app`, label
`MOZIKA 8`, launchable `.MainActivity`.

## Storage

- Library JSON: app-internal `files/library.json`.
- Downloads: `Music/MOZIKA 8` through MediaStore (visible in any file manager).
- Cloud sync placeholders live in `Config.kt`; unconfigured builds stay local.

## Install

The APK is signed, so sideloading works: transfer the file, open it, allow
installs from the file manager or browser when asked.
