# MOZIKA 8

Premium deep navy music / audio app with electric blue, cyan and violet accents.
Three real, installable apps — no website,
no PWA, no WebView.

| Platform | Stack | Output |
| --- | --- | --- |
| Windows 10 / 11 | WPF, .NET 8 (self-contained), Media Foundation | `MOZIKA8-Setup-1.0.5.exe` (NSIS) |
| Android 6+ | Kotlin, Jetpack Compose, Media3 ExoPlayer | signed `MOZIKA8-1.0.5.apk` |
| iPhone / iPad (iOS 16+) | SwiftUI, AVPlayer | Xcode project (build on macOS) |

## Features

- Local library: import your own audio, artwork and metadata.
- Playlists, favorites and recently played history.
- Search official catalogs (Deezer / iTunes 30-second previews), free full-length archive.org music, and direct audio links.
- Downloader saves previews and direct files to `Music/MOZIKA 8`; progress, retry, real files.
- Player: seek, shuffle, repeat, volume, background audio, lock-screen / media keys.
- Animated brand mark: the "8" logo doubles as an equalizer, pulsing live in the
  header and on the launcher icon.
- Google sign-in with Supabase sync of playlists, favorites and history.
  Audio never uploads and the app still works fully offline.
- No DRM bypass, no full-track ripping from Spotify / Apple Music / YouTube.

## What changed in 1.0.5

- Search now also returns **free, full-length music** from archive.org
  collections that publish Creative Commons / public-domain audio (netlabels,
  open-source audio, live music archive). Real MP3/OGG/FLAC files with real
  duration, marked FREE; play and save work offline.
- Commercial catalogue results keep the official 30-second preview label.
- Still no yt-dlp or DRM bypass.

## What changed in 1.0.4

- Protected links (YouTube, Spotify, SoundCloud) offer **Open page** instead of
  an active Save button that can never succeed, and Save explains why.

## What changed in 1.0.3

- Cloud is now wired in every build: Google sign-in and sync of playlists,
  favorites and history through Supabase. Session survives restarts; the same
  account restores everything after a reinstall.
- Supabase schema corrected to the one the apps actually use (`mozika8_state`,
  one row per user, RLS by `auth.uid()`), so sync works on a fresh project.
- Offline-first is unchanged: no account, no network, everything local.

## What changed in 1.0.2

- Preview honesty: 30-second previews show their real length and a `PREVIEW` badge;
  the full catalog length is displayed separately and never used as play time.
- Playback: failure counter, seek clamping, local-file check; no more silent stops.
- Links: Deezer/Apple resolve; Spotify/YouTube/SoundCloud pages are identified and
  explained (protected streams, direct audio URL only). No DRM bypass.
- Downloads: progress, speed, size, cancel, real errors; files named
  `Title - Artist (30s preview).mp3` when they are previews.
- Library/playlists: auto-import downloads, missing-file detection, playlist create
  crash fixed, reorder and persistence verified.
- Design: deep navy with electric blue, cyan and violet; glass cards, animated
  transitions and a playback-gated equalizer. Same palette on Windows, Android, iOS.
- Dialogs: Windows prompt/confirm/info crash fixed.

## Branding

All icons and launcher art are generated from one master file:

```
branding/mozika8-logo-1024.png     master, transparent corners
branding/mozika8-icon-opaque-1024.png  full-bleed icon (iOS / store art)
branding/app.ico                  multi-size Windows icon
branding/mozika8-logo-{size}.png  web + store sizes
tools/make-logo.ps1               regenerates everything above
tools/make-android-icons.ps1      regenerates Android mipmaps
```

## Layout

```
mozika8/
  desktop-windows/   WPF app + NSIS script (installer.nsi)
  android-native/    Gradle project (app/, keystore.properties)
  ios-native/        SwiftUI sources + project.yml (XcodeGen)
  docs/              IOS.md, WINDOWS.md, ANDROID.md
  screenshots/       real Windows screenshots used on the site
```

## Build

Windows (from `desktop-windows`):

```powershell
& "..\..\dotnet-sdk\dotnet.exe" publish "Mozika8.Desktop\Mozika8.Desktop.csproj" -c Release `
  -r win-x64 --self-contained true -p:PublishSingleFile=false -o "..\..\release\windows"
& "C:\Users\setup\AppData\Local\electron-builder\Cache\nsis\nsis-3.0.4.1\Bin\makensis.exe" installer.nsi
```

Android (from `android-native`): `gradlew.bat :app:assembleRelease`.

iOS: see `docs/IOS.md` — requires macOS and Xcode.

## Downloads

Public release: https://github.com/l24-star/mozika8/releases/tag/mozika8-v1.0.5

Product page: https://l24-stargithubio.vercel.app/its-me-louay/mozika8/
