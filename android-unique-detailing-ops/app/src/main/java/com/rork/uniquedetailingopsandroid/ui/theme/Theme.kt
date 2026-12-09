package com.rork.uniquedetailingopsandroid.ui.theme

import android.app.Activity
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import com.rork.uniquedetailingopsandroid.R
import com.rork.uniquedetailingopsandroid.data.AppAppearance

/**
 * Brand design tokens for Unique Motorworks (logo colours: white, red #F10D43, black), ported 1:1 from the iOS Theme.
 *
 * Every token is *semantic* (`canvas`, `surface`, `textPrimary`): a screen never
 * names a literal black or white, and the light theme is a designed palette
 * rather than an inversion of the dark one.
 *
 * Dynamic colour is deliberately NOT used — Material You would repaint the
 * studio's crimson with the phone's wallpaper, and the accent is taken from the
 * wordmark's underline.
 */
@Immutable
data class BrandColors(
    /** Lets components pick the matching logo artwork and system bar icons. */
    val isDark: Boolean,
    val canvas: Color,
    val surface: Color,
    val surfaceElevated: Color,
    val textPrimary: Color,
    val textSecondary: Color,
    val textTertiary: Color,
    val accent: Color,
    val divider: Color,
    val success: Color,
    val warning: Color,
    val info: Color,
)

/** Dark is the studio's identity — a workshop tablet lives in a dim bay. */
private val DarkBrand = BrandColors(
    isDark = true,
    canvas = Color(0xFF0A0A0B),
    surface = Color(0xFF17171B),
    surfaceElevated = Color(0xFF1F1F24),
    textPrimary = Color(0xFFF5F5F0),
    textSecondary = Color(0xFF8B8B90),
    textTertiary = Color(0xFF5E5E64),
    accent = Color(0xFFF10D43),
    divider = Color(0xFF2A2A2E),
    success = Color(0xFF2E9E5B),
    warning = Color(0xFFD98324),
    info = Color(0xFF3D7EC4),
)

/** Light is separately designed: accents darken so contrast holds on white. */
private val LightBrand = BrandColors(
    isDark = false,
    canvas = Color(0xFFF3F3F5),
    surface = Color(0xFFFFFFFF),
    surfaceElevated = Color(0xFFEBEBF0),
    textPrimary = Color(0xFF101014),
    textSecondary = Color(0xFF66666E),
    textTertiary = Color(0xFF94949C),
    accent = Color(0xFFD90B3C),
    divider = Color(0xFFDDDDE2),
    success = Color(0xFF1C7D44),
    warning = Color(0xFFA85E0C),
    info = Color(0xFF1F5FA8),
)

val LocalBrandColors = staticCompositionLocalOf { DarkBrand }

/** Shared metrics: cards 16dp, controls 12dp, gutter 16dp. */
object Metrics {
    val cardRadius: Dp = 16.dp
    val controlRadius: Dp = 12.dp
    val gutter: Dp = 16.dp
    /** No touch target is ever smaller than this. */
    val minTouchTarget: Dp = 48.dp
}

/** Convenience accessor mirroring `Theme.accent` on iOS. */
object Brand {
    val colors: BrandColors
        @Composable get() = LocalBrandColors.current
}

/**
 * Inter, bundled as static instances cut from the variable font and subset to
 * Latin + Cyrillic. It is the closest widely-licensed match to the SF Pro the
 * iOS build uses; Roboto (the platform default) has noticeably wider Cyrillic
 * and a taller x-height, which is what made the same screens read differently.
 */
private val Inter = FontFamily(
    Font(R.font.inter_regular, FontWeight.Normal),
    Font(R.font.inter_medium, FontWeight.Medium),
    Font(R.font.inter_semibold, FontWeight.SemiBold),
    Font(R.font.inter_bold, FontWeight.Bold),
)

/**
 * Brand font plus tabular figures. `tnum` is what stops money, times and counts
 * from shifting width as digits change — the Android equivalent of the
 * `.monospacedDigit()` the iOS build uses on every numeric column.
 */
private fun TextStyle.brand(): TextStyle =
    copy(fontFamily = Inter, fontFeatureSettings = "tnum")

/**
 * Every role is re-cut, not just the ones we override: a Material component we
 * never styled by hand (dialog buttons, menu items) would otherwise fall back
 * to Roboto and break the page mid-screen.
 */
private fun brandTypography(): Typography {
    val base = Typography()
    return Typography(
        displayLarge = base.displayLarge.brand(),
        displayMedium = base.displayMedium.brand(),
        displaySmall = base.displaySmall.brand(),
        headlineLarge = base.headlineLarge.brand(),
        headlineMedium = base.headlineMedium.brand(),
        headlineSmall = base.headlineSmall.brand(),
        titleLarge = TextStyle(fontSize = 26.sp, fontWeight = FontWeight.Bold, letterSpacing = (-0.4).sp).brand(),
        titleMedium = TextStyle(fontSize = 19.sp, fontWeight = FontWeight.Bold).brand(),
        titleSmall = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.Bold).brand(),
        bodyLarge = TextStyle(fontSize = 15.sp).brand(),
        bodyMedium = TextStyle(fontSize = 14.sp).brand(),
        bodySmall = TextStyle(fontSize = 13.sp).brand(),
        labelLarge = base.labelLarge.brand(),
        labelMedium = base.labelMedium.brand(),
        labelSmall = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Medium).brand(),
    )
}

private val BrandTypography = brandTypography()

@Composable
fun AppTheme(
    appearance: AppAppearance = AppAppearance.DARK,
    content: @Composable () -> Unit,
) {
    val isDark = when (appearance) {
        AppAppearance.SYSTEM -> isSystemInDarkTheme()
        AppAppearance.LIGHT -> false
        AppAppearance.DARK -> true
    }
    val brand = if (isDark) DarkBrand else LightBrand

    // Material's own scheme is bound to the same tokens, so any Material
    // component (dialog, sheet, switch) inherits the studio palette.
    val colorScheme = if (isDark) {
        darkColorScheme(
            primary = brand.accent,
            onPrimary = Color.White,
            secondary = brand.surfaceElevated,
            onSecondary = brand.textPrimary,
            background = brand.canvas,
            onBackground = brand.textPrimary,
            surface = brand.surface,
            onSurface = brand.textPrimary,
            surfaceVariant = brand.surfaceElevated,
            onSurfaceVariant = brand.textSecondary,
            error = brand.accent,
            onError = Color.White,
            outline = brand.divider,
            outlineVariant = brand.divider,
        )
    } else {
        lightColorScheme(
            primary = brand.accent,
            onPrimary = Color.White,
            secondary = brand.surfaceElevated,
            onSecondary = brand.textPrimary,
            background = brand.canvas,
            onBackground = brand.textPrimary,
            surface = brand.surface,
            onSurface = brand.textPrimary,
            surfaceVariant = brand.surfaceElevated,
            onSurfaceVariant = brand.textSecondary,
            error = brand.accent,
            onError = Color.White,
            outline = brand.divider,
            outlineVariant = brand.divider,
        )
    }

    // The status and navigation bar icons follow the studio's theme, not the
    // device's: a dark app under dark system icons is an unreadable top edge.
    val view = LocalView.current
    if (!view.isInEditMode) {
        SideEffect {
            val window = (view.context as? Activity)?.window ?: return@SideEffect
            val controller = WindowCompat.getInsetsController(window, view)
            controller.isAppearanceLightStatusBars = !isDark
            controller.isAppearanceLightNavigationBars = !isDark
        }
    }

    CompositionLocalProvider(LocalBrandColors provides brand) {
        MaterialTheme(
            colorScheme = colorScheme,
            typography = BrandTypography,
            shapes = androidx.compose.material3.Shapes(
                small = RoundedCornerShape(Metrics.controlRadius),
                medium = RoundedCornerShape(Metrics.cardRadius),
                large = RoundedCornerShape(20.dp),
            ),
            content = content,
        )
    }
}
