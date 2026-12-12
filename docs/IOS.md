# MOZIKA 8 — iOS

Native SwiftUI app. No WebView, no website wrapper.

## Requirements

- A Mac with **Xcode 15** or newer (iOS 16+ deployment target).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) — `brew install xcodegen`.
- An Apple Developer account for a real device / App Store build.
  A free Apple ID works, but the app then expires after 7 days and needs re-signing.

Windows cannot compile or sign iOS apps. The sources in this folder are the
complete project input; building them requires macOS.

## Build

```bash
cd mozika8/ios-native
xcodegen generate
open Mozika8.xcodeproj
```

Then in Xcode:

1. Select the `Mozika8` target → *Signing & Capabilities*.
2. Pick your Team. Change the bundle id if `com.mozika8.app` is already taken.
3. Choose your iPhone or a simulator and press **Run**.

## Install on a device without a Mac App Store listing

- **Ad Hoc / development**: connect the iPhone, select it as the run target, Run.
- **TestFlight**: Product → Archive → Distribute App → App Store Connect → TestFlight.
  Testers install via the TestFlight app; no App Store review needed for internal testers.
- **App Store**: same archive, submit for review.

An `.ipa` cannot be produced without macOS + a signing certificate.

## Project layout

| Path | Purpose |
| --- | --- |
| `project.yml` | XcodeGen project definition (target, bundle id, assets, Info.plist). |
| `Mozika8/App/Mozika8App.swift` | App entry point. |
| `Mozika8/Core/` | Models, JSON store, AVPlayer engine, catalog search, downloads, cloud sync. |
| `Mozika8/UI/` | Theme, shared components, and the six screens. |
| `Mozika8/Assets.xcassets/` | App icon (1024 px), accent colour, launch colour. |
| `Mozika8/Info.plist` | Background audio, file sharing, `mozika8://` URL scheme. |

## Features

- Local library with import from Files, favorites, history, playlists.
- Official 30-second previews (Deezer/iTunes) and direct audio links.
  Spotify / Apple Music / YouTube full tracks and DRM content are rejected.
- Downloads are written to `Documents/MOZIKA 8` and exposed through the Files app
  (`UIFileSharingEnabled`).
- Background playback, lock-screen controls, shuffle and repeat.
- Optional Google sign-in + cloud sync of playlists, favorites and history
  through Supabase. Audio files never sync; the app is local-first and works
  fully offline.

## Cloud sync setup (optional)

Edit `Mozika8/Core/Cloud.swift`:

```swift
enum CloudConfig {
    static let supabaseURL = "https://YOUR-PROJECT.supabase.co"
    static let supabaseAnonKey = "YOUR-ANON-KEY"
    static let redirect = "mozika8://auth"
}
```

In Supabase: enable the Google provider, add
`https://YOUR-PROJECT.supabase.co/auth/v1/callback` to the Google console and
`mozika8://auth` to the Supabase redirect allow-list.

Unconfigured builds simply hide the cloud controls and stay local.
