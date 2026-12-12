package com.mozika8.app

/**
 * Cloud sync configuration.
 *
 * Leave both values empty to run MOZIKA 8 fully offline and local-first.
 * Fill them in with your own Supabase project to enable Google sign-in and sync.
 * The table SQL lives in `docs/supabase.sql`.
 */
object Config {
    const val SUPABASE_URL = "https://eyfampwpkesnrrilrymt.supabase.co"
    const val SUPABASE_ANON_KEY = "sb_publishable_tQGbv7BZ4JLLQ3XOtja_pw_VYdbOyuc"

    /** Deep link Supabase returns to after Google sign-in. */
    const val AUTH_REDIRECT = "mozika8://auth"

    /** Public site used on the About screen. */
    const val SITE_URL = "https://l24-stargithubio.vercel.app/its-me-louay/"
    const val VERSION = "1.0.5"

    val configured: Boolean
        get() = SUPABASE_URL.startsWith("https://") && SUPABASE_ANON_KEY.isNotBlank()
}
