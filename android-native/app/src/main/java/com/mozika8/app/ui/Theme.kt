package com.mozika8.app.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

// Brand palette: deep navy with electric blue, cyan and a touch of violet.
// The legacy names are kept so every screen picks up the new look at once.
val BrandRed = Color(0xFF5B95FF)       // electric blue (primary accent)
val BrandRedDark = Color(0xFF8B5CF6)   // violet
val BrandGlow = Color(0x332F6BFF)
val BrandCyan = Color(0xFF22D3EE)
val BrandViolet = Color(0xFF8B5CF6)
val DeepNavy = Color(0xFF070C1B)

private val DarkScheme = darkColorScheme(
    primary = BrandRed,
    onPrimary = Color.White,
    primaryContainer = Color(0xFF15254D),
    onPrimaryContainer = Color(0xFFDCE8FF),
    secondary = BrandCyan,
    onSecondary = Color(0xFF00323A),
    tertiary = BrandViolet,
    onTertiary = Color.White,
    background = DeepNavy,
    onBackground = Color(0xFFEFF4FF),
    surface = Color(0xFF0B1430),
    onSurface = Color(0xFFEFF4FF),
    surfaceVariant = Color(0xFF101E3F),
    onSurfaceVariant = Color(0xFF93A7CC),
    outline = Color(0xFF22375F),
    outlineVariant = Color(0xFF18294A),
    error = Color(0xFFFB7185),
    onError = Color(0xFF3B0510),
    errorContainer = Color(0xFF3A1220),
    onErrorContainer = Color(0xFFFFD9DF)
)

private val LightScheme = lightColorScheme(
    primary = Color(0xFF2F6BFF),
    onPrimary = Color.White,
    primaryContainer = Color(0xFFDCE8FF),
    onPrimaryContainer = Color(0xFF0B1733),
    secondary = Color(0xFF0EA5E9),
    onSecondary = Color.White,
    tertiary = Color(0xFF6D4BFF),
    onTertiary = Color.White,
    background = Color(0xFFF4F8FF),
    onBackground = Color(0xFF0B1733),
    surface = Color(0xFFFFFFFF),
    onSurface = Color(0xFF0B1733),
    surfaceVariant = Color(0xFFEDF3FF),
    onSurfaceVariant = Color(0xFF5A6C8C),
    outline = Color(0xFFD7E1F5),
    outlineVariant = Color(0xFFE7EEFF),
    error = Color(0xFFC62828),
    onError = Color.White
)

private val MozikaType = Typography(
    displaySmall = TextStyle(fontSize = 32.sp, lineHeight = 38.sp, fontWeight = FontWeight.Bold, letterSpacing = (-0.6).sp),
    headlineMedium = TextStyle(fontSize = 26.sp, lineHeight = 32.sp, fontWeight = FontWeight.Bold, letterSpacing = (-0.4).sp),
    titleLarge = TextStyle(fontSize = 20.sp, lineHeight = 26.sp, fontWeight = FontWeight.SemiBold),
    titleMedium = TextStyle(fontSize = 16.sp, lineHeight = 22.sp, fontWeight = FontWeight.SemiBold),
    titleSmall = TextStyle(fontSize = 14.5.sp, lineHeight = 20.sp, fontWeight = FontWeight.SemiBold),
    bodyLarge = TextStyle(fontSize = 15.sp, lineHeight = 22.sp),
    bodyMedium = TextStyle(fontSize = 13.5.sp, lineHeight = 19.sp),
    bodySmall = TextStyle(fontSize = 12.sp, lineHeight = 16.sp),
    labelLarge = TextStyle(fontSize = 13.5.sp, lineHeight = 18.sp, fontWeight = FontWeight.SemiBold),
    labelMedium = TextStyle(fontSize = 11.5.sp, lineHeight = 15.sp, fontWeight = FontWeight.Medium, letterSpacing = 0.2.sp),
    labelSmall = TextStyle(fontSize = 10.5.sp, lineHeight = 14.sp, fontWeight = FontWeight.Medium, letterSpacing = 0.6.sp)
)

@Composable
fun MozikaTheme(theme: String, content: @Composable () -> Unit) {
    val dark = when (theme) {
        "light" -> false
        "system" -> isSystemInDarkTheme()
        else -> true
    }
    MaterialTheme(
        colorScheme = if (dark) DarkScheme else LightScheme,
        typography = MozikaType,
        content = content
    )
}

fun formatDuration(ms: Long): String {
    if (ms <= 0) return "--:--"
    val total = ms / 1000
    val m = total / 60
    val s = total % 60
    return "%d:%02d".format(m, s)
}

fun formatBytes(bytes: Long): String {
    if (bytes <= 0) return "0 MB"
    val mb = bytes / 1048576.0
    return if (mb < 0.1) "< 0.1 MB" else "%.1f MB".format(mb)
}
