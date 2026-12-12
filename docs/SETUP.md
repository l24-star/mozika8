# MOZIKA 8 — Cloud setup (Google sign-in and sync)

MOZIKA 8 is local-first on all three platforms: the library, downloads and
playback work with no account and no network. Google sign-in only adds sync of
playlists, favorites and history between devices.

The 1.0.5 builds already ship with a working Supabase project, so users do not
have to configure anything. This page documents how that project is set up and
how to point the apps at your own.

## 1. Create the Supabase project

1. <https://supabase.com> → **New project** (free tier is enough).
2. Open **SQL Editor**, paste [`supabase.sql`](./supabase.sql), run it.
   It creates `public.mozika8_state` (one row per user) with Row Level Security
   restricted to `auth.uid() = user_id`.
3. **Authentication → Sign In / Providers → Google** → enable.
4. In **Google Cloud Console** (<https://console.cloud.google.com>) under
   **Google Auth Platform**:
   - Create a project, then fill **Branding** (app name, support + contact email).
   - **Audience**: **External**; add your address under **Test users** while the
     app is unverified.
   - **Clients → Create client → Web application**.
   - Authorized redirect URI: `https://<YOUR-PROJECT>.supabase.co/auth/v1/callback`.
   - Put the client ID and secret into the Supabase Google provider, save.
5. Copy **Project URL** and the **publishable key** (or the legacy `anon public`
   key) from **Project Settings → API**.

The publishable/anon key is public by design; Row Level Security keeps each
user's rows private. Never ship a `secret`/`service_role` key.

## 2. Redirect URLs

**Authentication → URL Configuration**:

- Site URL: `https://l24-stargithubio.vercel.app/its-me-louay/`
- Redirect URLs:
  - `mozika8://auth` (Android and iOS)
  - `http://127.0.0.1:53682/callback` (Windows loopback sign-in)

Windows tries ports 53682–53691; add the extra loopback URLs if the first one is
busy on your machine.

## 3. Add the keys per platform

| Platform | File | Fields |
| --- | --- | --- |
| Windows | `desktop-windows/Mozika8.Desktop/Config.cs` | `SupabaseUrl`, `SupabaseAnonKey` |
| Android | `android-native/app/src/main/java/com/mozika8/app/Config.kt` | `SUPABASE_URL`, `SUPABASE_ANON_KEY` |
| iOS | `ios-native/Mozika8/Core/Cloud.swift` | `CloudConfig.supabaseUrl`, `CloudConfig.supabaseAnonKey` |

Rebuild after editing. With both values empty the apps stay fully offline and
Settings says cloud sync is not configured.

## 4. What syncs

| Synced (Supabase) | Stays local |
| --- | --- |
| Playlists and their order | Audio files |
| Favorites | Download folder paths |
| History (last 120 entries) | Device preferences |
| Theme preference | Session tokens |

Audio never uploads.

## 5. Legal note

MOZIKA 8 only saves **direct audio links** the user is allowed to fetch, plus
**official 30-second previews** from Deezer and Apple Music. It does not bypass
DRM or rip YouTube / Spotify / Apple Music full tracks.
