# MOZIKA 8 — Windows

Native WPF app on .NET 8, self-contained (no runtime install). Plays through
Media Foundation, reads tags with TagLibSharp, stores JSON in
`%APPDATA%\MOZIKA 8`.

## Build & package

```powershell
# from mozika8/desktop-windows
& "..\..\dotnet-sdk\dotnet.exe" publish "Mozika8.Desktop\Mozika8.Desktop.csproj" `
  -c Release -r win-x64 --self-contained true -p:PublishSingleFile=false `
  -o "..\..\release\windows"

& "$env:LOCALAPPDATA\electron-builder\Cache\nsis\nsis-3.0.4.1\Bin\makensis.exe" installer.nsi
```

Result:

- `release\windows\` — published app folder (what the installer copies).
- `release\MOZIKA8-Setup-1.0.5.exe` - per-user NSIS installer, no admin rights.

## What the installer does

- Copies the published folder to `%LOCALAPPDATA%\Programs\MOZIKA 8`.
- Desktop shortcut + Start-menu folder + Uninstall shortcut.
- Uninstall registry entry under `HKCU` (name, version, icon, uninstall string).
- Silent switches: `/S` to install, `Uninstall.exe /S` to remove.

Verified end to end: install → shortcut + registry present → uninstall removes
the folder, shortcuts and registry keys.

## Runtime files

| Path | Contents |
| --- | --- |
| `%APPDATA%\MOZIKA 8\library.json` | tracks, favorites, history, playlists, prefs |
| `%APPDATA%\MOZIKA 8\art\` | cached artwork from downloaded previews |
| `Music\MOZIKA 8\` | downloaded audio files |

Saves are atomic with retry, because antivirus can briefly lock freshly written
files.

## Hidden test flags

- `MOZIKA 8.exe --selftest` — headless check: search, resolve, DRM rejection, download, playback.
- `--seed` — download demo tracks, create a playlist and favorites.
- `--shots` — render the UI to `mozika8\screenshots\`.
