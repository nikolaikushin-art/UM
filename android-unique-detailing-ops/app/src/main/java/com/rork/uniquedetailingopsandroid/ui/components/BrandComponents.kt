package com.rork.uniquedetailingopsandroid.ui.components

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.DirectionsCar
import androidx.compose.material.icons.filled.Error
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.R
import com.rork.uniquedetailingopsandroid.data.JobStatus
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import com.rork.uniquedetailingopsandroid.ui.theme.Metrics

/* -------------------------------------------------------------------------- */
/* Brand mark                                                                 */
/* -------------------------------------------------------------------------- */

/**
 * The Unique Motorworks logo — the brand file itself, never a typographic
 * imitation. Two artworks ship (white "UNIQUE" for the dark canvas, near-black
 * for the light one) exactly as the iOS asset catalogue does. The mark is
 * stacked and slanted (≈1.45 : 1), so it needs more height than a wordmark.
 */
@Composable
fun BrandMark(large: Boolean = false, modifier: Modifier = Modifier) {
    Image(
        painter = painterResource(
            id = if (Brand.colors.isDark) R.drawable.brand_logo_dark else R.drawable.brand_logo_light,
        ),
        contentDescription = "Unique Motorworks",
        contentScale = ContentScale.Fit,
        modifier = modifier.height(if (large) 104.dp else 40.dp),
    )
}

/**
 * LT · EN · RU pill switcher, shown before sign-in so a new staff member can
 * read the app from the first screen. The same choice lives in Studio → Appearance.
 */
@Composable
fun LanguageSwitcher(
    selected: com.rork.uniquedetailingopsandroid.data.AppLanguage,
    onSelect: (com.rork.uniquedetailingopsandroid.data.AppLanguage) -> Unit,
) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        com.rork.uniquedetailingopsandroid.data.AppLanguage.entries.forEach { language ->
            val isSelected = language == selected
            Box(
                Modifier
                    .clip(CircleShape)
                    .background(if (isSelected) Brand.colors.accent else Brand.colors.surfaceElevated)
                    .clickable { onSelect(language) }
                    .defaultMinSize(minWidth = 48.dp, minHeight = 34.dp)
                    .padding(horizontal = 12.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = language.code,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = if (isSelected) Color.White else Brand.colors.textSecondary,
                )
            }
        }
    }
}

/** Thin brand-red rule — the red of MOTORWORKS in the logo. */
@Composable
fun AccentRule(width: Dp = 28.dp) {
    Box(
        Modifier
            .width(width)
            .height(2.dp)
            .clip(CircleShape)
            .background(Brand.colors.accent),
    )
}

/* -------------------------------------------------------------------------- */
/* Cards & sections                                                           */
/* -------------------------------------------------------------------------- */

/** The standard elevated card treatment used on every screen. */
@Composable
fun BrandCard(
    modifier: Modifier = Modifier,
    padding: Dp = 14.dp,
    borderColor: Color? = null,
    onClick: (() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Metrics.cardRadius))
            .background(Brand.colors.surface)
            .border(
                BorderStroke(1.dp, borderColor ?: Brand.colors.divider),
                RoundedCornerShape(Metrics.cardRadius),
            )
            // Always applied, never conditionally: a composable that remembers
            // state must not appear and disappear from the composition.
            .pressable(enabled = onClick != null, onClick = onClick ?: {})
            .padding(padding),
        content = content,
    )
}

@Composable
fun SectionHeader(
    title: String,
    trailing: String? = null,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier = modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(
                text = title,
                fontSize = 17.sp,
                fontWeight = FontWeight.Bold,
                color = Brand.colors.textPrimary,
            )
            AccentRule()
        }
        Spacer(Modifier.weight(1f))
        if (trailing != null) {
            Text(
                text = trailing,
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                color = Brand.colors.textSecondary,
            )
        }
    }
}

/** Small key/value stat used in dashboard headers. */
@Composable
fun StatBlock(
    caption: String,
    value: String,
    modifier: Modifier = Modifier,
    tint: Color? = null,
) {
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Text(
            text = caption,
            fontSize = 12.sp,
            color = Brand.colors.textSecondary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            text = value,
            fontSize = 19.sp,
            fontWeight = FontWeight.Bold,
            color = tint ?: Brand.colors.textPrimary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/* -------------------------------------------------------------------------- */
/* Status & progress                                                          */
/* -------------------------------------------------------------------------- */

@Composable
fun statusTint(status: JobStatus): Color = when (status) {
    JobStatus.SCHEDULED -> Brand.colors.success
    JobStatus.CHECKED_IN -> Brand.colors.warning
    JobStatus.PENDING -> Brand.colors.surfaceElevated
    JobStatus.IN_PROGRESS -> Brand.colors.accent
    JobStatus.READY -> Brand.colors.success
    JobStatus.DONE -> Brand.colors.success
}

/**
 * Darker fills for white text in the dark palette (contrast ≥ 4.5:1, WCAG AA);
 * the light palette's colours already pass. Same values as web and iOS.
 */
@Composable
fun statusFill(status: JobStatus): Color {
    if (!Brand.colors.isDark) return statusTint(status)
    return when (status) {
        JobStatus.SCHEDULED, JobStatus.READY, JobStatus.DONE -> Color(0xFF1F7A45)
        JobStatus.CHECKED_IN -> Color(0xFFA85F12)
        JobStatus.IN_PROGRESS -> Color(0xFFD10F38)
        JobStatus.PENDING -> Brand.colors.surfaceElevated
    }
}

@Composable
fun StatusBadge(status: JobStatus, compact: Boolean = false) {
    val background = statusFill(status)
    val foreground =
        if (status == JobStatus.PENDING) Brand.colors.textPrimary else Color.White
    Text(
        text = status.title,
        fontSize = if (compact) 11.sp else 12.sp,
        fontWeight = FontWeight.SemiBold,
        color = foreground,
        maxLines = 1,
        modifier = Modifier
            .clip(CircleShape)
            .background(background)
            .padding(
                horizontal = if (compact) 8.dp else 10.dp,
                vertical = if (compact) 4.dp else 5.dp,
            ),
    )
}

@Composable
fun BrandProgressBar(
    value: Float,
    modifier: Modifier = Modifier,
    height: Dp = 6.dp,
    tint: Color? = null,
) {
    val animated by animateFloatAsState(
        targetValue = value.coerceIn(0f, 1f),
        animationSpec = spring(dampingRatio = 0.8f, stiffness = 220f),
        label = "progress",
    )
    Box(
        modifier
            .fillMaxWidth()
            .height(height)
            .clip(CircleShape)
            .background(Brand.colors.surfaceElevated),
    ) {
        Box(
            Modifier
                .fillMaxWidth(animated)
                .height(height)
                .clip(CircleShape)
                .background(tint ?: Brand.colors.accent),
        )
    }
}

/** Circular progress dial used for the daily target. */
@Composable
fun RingGauge(progress: Float, value: String, caption: String, size: Dp = 108.dp) {
    val animated by animateFloatAsState(
        targetValue = progress.coerceIn(0f, 1f),
        animationSpec = spring(dampingRatio = 0.8f, stiffness = 180f),
        label = "ring",
    )
    val track = Brand.colors.surfaceElevated
    val accent = Brand.colors.accent

    Box(Modifier.size(size), contentAlignment = Alignment.Center) {
        androidx.compose.foundation.Canvas(Modifier.fillMaxSize()) {
            val stroke = 10.dp.toPx()
            drawCircle(color = track, style = Stroke(width = stroke))
            drawArc(
                color = accent,
                startAngle = -90f,
                sweepAngle = 360f * animated,
                useCenter = false,
                style = Stroke(width = stroke, cap = StrokeCap.Round),
            )
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(
                text = value,
                fontSize = 22.sp,
                fontWeight = FontWeight.Bold,
                color = Brand.colors.textPrimary,
            )
            Text(text = caption, fontSize = 11.sp, color = Brand.colors.textSecondary)
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Buttons                                                                    */
/* -------------------------------------------------------------------------- */

/**
 * Press-down scale feedback used on every custom tappable surface.
 *
 * `enabled` comes first so the click stays a trailing lambda at every call site
 * — with the lambda declared first, `.pressable { ... }` would silently bind to
 * the Boolean instead.
 */
@Composable
fun Modifier.pressable(enabled: Boolean = true, onClick: () -> Unit): Modifier {
    val interaction = remember { MutableInteractionSource() }
    val isPressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (isPressed) 0.97f else 1f,
        animationSpec = tween(160),
        label = "press",
    )
    return this
        .scale(scale)
        .clickable(
            interactionSource = interaction,
            indication = null,
            enabled = enabled,
            onClick = onClick,
        )
}

/** Full-width primary action in the brand red. */
@Composable
fun PrimaryButton(
    title: String,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    enabled: Boolean = true,
    tint: Color? = null,
    onClick: () -> Unit,
) {
    val background by animateColorAsState(
        targetValue = if (enabled) tint ?: Brand.colors.accent else Brand.colors.surfaceElevated,
        label = "buttonTint",
    )
    val foreground = if (enabled) Color.White else Brand.colors.textTertiary
    val haptics = rememberHaptics()

    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(54.dp)
            .clip(CircleShape)
            .background(background)
            // The app draws its own controls, so it also has to supply the
            // feedback the platform would otherwise give for free — a master in
            // gloves often cannot tell a tap landed from the screen alone.
            .pressable(enabled) {
                haptics.confirm()
                onClick()
            },
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Icon(icon, contentDescription = null, tint = foreground, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(9.dp))
        }
        Text(text = title, fontSize = 17.sp, fontWeight = FontWeight.Bold, color = foreground)
    }
}

/** Secondary action: same metrics, quieter surface. */
@Composable
fun SecondaryButton(
    title: String,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    enabled: Boolean = true,
    tint: Color? = null,
    onClick: () -> Unit,
) {
    val foreground = if (enabled) tint ?: Brand.colors.textPrimary else Brand.colors.textTertiary
    val haptics = rememberHaptics()
    Row(
        modifier = modifier
            .defaultMinSize(minHeight = Metrics.minTouchTarget)
            .clip(RoundedCornerShape(Metrics.controlRadius))
            .background(Brand.colors.surface)
            .border(
                BorderStroke(1.dp, if (tint != null) tint.copy(alpha = 0.35f) else Brand.colors.divider),
                RoundedCornerShape(Metrics.controlRadius),
            )
            .pressable(enabled) {
                haptics.confirm()
                onClick()
            }
            .padding(horizontal = 14.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Icon(icon, contentDescription = null, tint = foreground, modifier = Modifier.size(16.dp))
            Spacer(Modifier.width(8.dp))
        }
        Text(text = title, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = foreground)
    }
}

/**
 * A control whose visible disc may be small, but whose hit area never drops
 * below the 48dp minimum.
 */
@Composable
fun BrandIconButton(
    icon: ImageVector,
    contentDescription: String,
    modifier: Modifier = Modifier,
    badge: Int = 0,
    tint: Color? = null,
    onClick: () -> Unit,
) {
    Box(
        modifier = modifier
            .size(Metrics.minTouchTarget)
            .pressable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .size(36.dp)
                .clip(CircleShape)
                .background(Brand.colors.surface)
                .border(BorderStroke(1.dp, Brand.colors.divider), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                icon,
                contentDescription = contentDescription,
                tint = tint ?: Brand.colors.textPrimary,
                modifier = Modifier.size(17.dp),
            )
        }
        if (badge > 0) {
            Box(
                Modifier
                    .align(Alignment.TopEnd)
                    .padding(top = 4.dp, end = 4.dp)
                    .size(17.dp)
                    .clip(CircleShape)
                    .background(Brand.colors.accent),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = minOf(badge, 9).toString(),
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = Color.White,
                )
            }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Banners, rows, empty states                                                */
/* -------------------------------------------------------------------------- */

/**
 * Inline failure. The person sees what to do next — never an error code.
 *
 * A refusal also carries the heavier haptic, distinct from a confirmation, so a
 * failed save is felt as well as seen.
 */
@Composable
fun InlineErrorBanner(message: String, modifier: Modifier = Modifier) {
    val haptics = rememberHaptics()
    androidx.compose.runtime.LaunchedEffect(message) { haptics.reject() }
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Metrics.controlRadius))
            .background(Brand.colors.accent.copy(alpha = 0.10f))
            .border(
                BorderStroke(1.dp, Brand.colors.accent.copy(alpha = 0.35f)),
                RoundedCornerShape(Metrics.controlRadius),
            )
            .padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(
            Icons.Filled.Error,
            contentDescription = null,
            tint = Brand.colors.accent,
            modifier = Modifier.size(15.dp),
        )
        Text(
            text = message,
            fontSize = 13.sp,
            fontWeight = FontWeight.Medium,
            color = Brand.colors.accent,
        )
    }
}

/** The mirror of the error banner, so success and failure read the same way. */
@Composable
fun SuccessBanner(message: String, modifier: Modifier = Modifier) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Metrics.controlRadius))
            .background(Brand.colors.success.copy(alpha = 0.10f))
            .border(
                BorderStroke(1.dp, Brand.colors.success.copy(alpha = 0.35f)),
                RoundedCornerShape(Metrics.controlRadius),
            )
            .padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(
            Icons.Filled.CheckCircle,
            contentDescription = null,
            tint = Brand.colors.success,
            modifier = Modifier.size(15.dp),
        )
        Text(
            text = message,
            fontSize = 13.sp,
            fontWeight = FontWeight.Medium,
            color = Brand.colors.success,
        )
    }
}

@Composable
fun InfoRow(
    icon: ImageVector,
    title: String,
    value: String = "",
    tint: Color? = null,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .padding(vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            icon,
            contentDescription = null,
            tint = Brand.colors.textTertiary,
            modifier = Modifier.size(15.dp),
        )
        Spacer(Modifier.width(12.dp))
        Text(text = title, fontSize = 13.sp, color = Brand.colors.textSecondary)
        Spacer(Modifier.weight(1f))
        if (value.isNotEmpty()) {
            Text(
                text = value,
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                color = tint ?: Brand.colors.textPrimary,
                textAlign = TextAlign.End,
            )
        }
    }
}

@Composable
fun EmptyState(
    icon: ImageVector,
    title: String,
    message: String,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = 24.dp, vertical = 44.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Icon(
            icon,
            contentDescription = null,
            tint = Brand.colors.textTertiary,
            modifier = Modifier.size(34.dp),
        )
        Text(
            text = title,
            fontSize = 16.sp,
            fontWeight = FontWeight.SemiBold,
            color = Brand.colors.textPrimary,
        )
        Text(
            text = message,
            fontSize = 14.sp,
            color = Brand.colors.textSecondary,
            textAlign = TextAlign.Center,
        )
    }
}

/* -------------------------------------------------------------------------- */
/* Vehicle thumbnail                                                          */
/* -------------------------------------------------------------------------- */

/** Deterministic tint per vehicle, used behind the photo and when none exists. */
private fun assetTint(assetName: String): List<Color> = when (assetName) {
    "bmw" -> listOf(Color(0xFF1F2933), Color(0xFF0D1116))
    "mercedes" -> listOf(Color(0xFF2A2F36), Color(0xFF12151A))
    "audi" -> listOf(Color(0xFF1B2733), Color(0xFF0C1118))
    "porsche" -> listOf(Color(0xFF242021), Color(0xFF100E0F))
    "toyota" -> listOf(Color(0xFF232A2F), Color(0xFF0E1113))
    else -> listOf(Color(0xFF24242A), Color(0xFF141418))
}

@Composable
fun VehicleThumb(
    assetName: String,
    modifier: Modifier = Modifier,
    width: Dp = 92.dp,
    height: Dp = 118.dp,
    plate: String? = null,
    photo: java.io.File? = null,
) {
    Box(
        modifier
            .width(width)
            .height(height)
            .clip(RoundedCornerShape(Metrics.controlRadius))
            .background(Brush.linearGradient(assetTint(assetName))),
        contentAlignment = Alignment.Center,
    ) {
        // The order's own photo when one was taken; otherwise a neutral mark
        // (no stock or generated car pictures).
        if (photo != null) {
            coil3.compose.AsyncImage(
                model = photo,
                contentDescription = null,
                contentScale = androidx.compose.ui.layout.ContentScale.Crop,
                modifier = Modifier.matchParentSize(),
            )
        } else run {
            Icon(
                Icons.Filled.DirectionsCar,
                contentDescription = null,
                tint = Color.White.copy(alpha = 0.32f),
                modifier = Modifier.size(if (width < 70.dp) 20.dp else 30.dp),
            )
        }
        if (plate != null && width >= 70.dp) {
            Text(
                text = plate,
                fontSize = 10.sp,
                fontWeight = FontWeight.SemiBold,
                color = Color.White.copy(alpha = 0.9f),
                maxLines = 1,
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .padding(bottom = 6.dp)
                    .clip(RoundedCornerShape(4.dp))
                    .background(Color.Black.copy(alpha = 0.55f))
                    .padding(horizontal = 5.dp, vertical = 2.dp),
            )
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Settings-idiom rows                                                        */
/* -------------------------------------------------------------------------- */

@Composable
fun NavRow(
    icon: ImageVector,
    title: String,
    modifier: Modifier = Modifier,
    detail: String? = null,
    value: String? = null,
    tint: Color? = null,
    onClick: (() -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .defaultMinSize(minHeight = Metrics.minTouchTarget)
            .pressable(enabled = onClick != null, onClick = onClick ?: {})
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier
                .size(30.dp)
                .clip(RoundedCornerShape(7.dp))
                .background(tint ?: Brand.colors.surfaceElevated),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                icon,
                contentDescription = null,
                tint = if (tint != null) Color.White else Brand.colors.textSecondary,
                modifier = Modifier.size(16.dp),
            )
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(
                text = title,
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                color = Brand.colors.textPrimary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (detail != null) {
                Text(
                    text = detail,
                    fontSize = 12.sp,
                    color = Brand.colors.textSecondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (value != null) {
            Spacer(Modifier.width(8.dp))
            Text(text = value, fontSize = 14.sp, color = Brand.colors.textSecondary, maxLines = 1)
        }
        if (trailing != null) {
            Spacer(Modifier.width(8.dp))
            trailing()
        } else if (onClick != null) {
            Spacer(Modifier.width(6.dp))
            Icon(
                Icons.AutoMirrored.Filled.KeyboardArrowRight,
                contentDescription = null,
                tint = Brand.colors.textTertiary,
                modifier = Modifier.size(18.dp),
            )
        }
    }
}

/** Inset-grouped list, the Settings idiom the Studio screen uses. */
@Composable
fun GroupedList(
    modifier: Modifier = Modifier,
    title: String? = null,
    footer: String? = null,
    content: @Composable () -> Unit,
) {
    Column(modifier = modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (title != null) {
            Text(
                text = title.uppercase(),
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                letterSpacing = 0.6.sp,
                color = Brand.colors.textSecondary,
                modifier = Modifier.padding(horizontal = 16.dp),
            )
        }
        Column(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(Metrics.cardRadius))
                .background(Brand.colors.surface)
                .border(BorderStroke(1.dp, Brand.colors.divider), RoundedCornerShape(Metrics.cardRadius)),
        ) {
            content()
        }
        if (footer != null) {
            Text(
                text = footer,
                fontSize = 12.sp,
                color = Brand.colors.textTertiary,
                modifier = Modifier.padding(horizontal = 16.dp),
            )
        }
    }
}

@Composable
fun RowDivider() {
    Box(
        Modifier
            .fillMaxWidth()
            .height(1.dp)
            .background(Brand.colors.divider),
    )
}

/* -------------------------------------------------------------------------- */
/* Filter pills & segmented control                                           */
/* -------------------------------------------------------------------------- */

data class PillOption<T>(val id: T, val label: String, val count: Int? = null)

@Composable
fun <T> FilterPills(
    options: List<PillOption<T>>,
    selection: T,
    modifier: Modifier = Modifier,
    onSelect: (T) -> Unit,
) {
    LazyRow(
        modifier = modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        contentPadding = PaddingValues(horizontal = Metrics.gutter),
    ) {
        items(options) { option ->
            val isActive = option.id == selection
            val haptics = rememberHaptics()
            val background by animateColorAsState(
                targetValue = if (isActive) Brand.colors.accent else Brand.colors.surface,
                label = "pillFill",
            )
            val outline by animateColorAsState(
                targetValue = if (isActive) Brand.colors.accent else Brand.colors.divider,
                label = "pillOutline",
            )
            Row(
                Modifier
                    .defaultMinSize(minHeight = 38.dp)
                    .clip(CircleShape)
                    .background(background)
                    .border(BorderStroke(1.dp, outline), CircleShape)
                    .pressable {
                        if (!isActive) haptics.select()
                        onSelect(option.id)
                    }
                    .padding(horizontal = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text(
                    text = option.label,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = if (isActive) Color.White else Brand.colors.textSecondary,
                    maxLines = 1,
                )
                if (option.count != null) {
                    Text(
                        text = option.count.toString(),
                        fontSize = 13.sp,
                        color = if (isActive) Color.White.copy(alpha = 0.8f) else Brand.colors.textTertiary,
                    )
                }
            }
        }
    }
}

@Composable
fun <T> Segmented(
    options: List<PillOption<T>>,
    selection: T,
    modifier: Modifier = Modifier,
    onSelect: (T) -> Unit,
) {
    Row(
        modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Metrics.controlRadius))
            .background(Brand.colors.surface)
            .border(BorderStroke(1.dp, Brand.colors.divider), RoundedCornerShape(Metrics.controlRadius))
            .padding(4.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        options.forEach { option ->
            val isActive = option.id == selection
            val haptics = rememberHaptics()
            val background by animateColorAsState(
                targetValue = if (isActive) Brand.colors.accent else Color.Transparent,
                label = "segmentFill",
            )
            Box(
                Modifier
                    .weight(1f)
                    .defaultMinSize(minHeight = 38.dp)
                    .clip(RoundedCornerShape(9.dp))
                    .background(background)
                    .pressable {
                        if (!isActive) haptics.select()
                        onSelect(option.id)
                    },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = option.label,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = if (isActive) Color.White else Brand.colors.textSecondary,
                    maxLines = 1,
                )
            }
        }
    }
}
