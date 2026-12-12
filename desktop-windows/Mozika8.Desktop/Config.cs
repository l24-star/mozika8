namespace Mozika8
{
    /// <summary>
    /// Optional cloud sync configuration.
    /// Leave empty to run MOZIKA 8 fully offline and local-first.
    /// Set these to your own Supabase project to enable Google sign-in and sync.
    /// Table SQL lives in docs/supabase.sql.
    /// </summary>
    public static class Config
    {
        public const string SupabaseUrl = "https://eyfampwpkesnrrilrymt.supabase.co";
        public const string SupabaseAnonKey = "sb_publishable_tQGbv7BZ4JLLQ3XOtja_pw_VYdbOyuc";
        public const string SiteUrl = "https://l24-stargithubio.vercel.app/its-me-louay/";
        public const string Version = "1.0.5";

        public static bool Configured =>
            !string.IsNullOrWhiteSpace(SupabaseUrl) &&
            SupabaseUrl.StartsWith("https://") &&
            !string.IsNullOrWhiteSpace(SupabaseAnonKey);
    }
}
