package com.rork.uniquedetailingopsandroid.ui.components

import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.Tr

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.Spring
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.StaffRole
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import com.rork.uniquedetailingopsandroid.ui.theme.UMIcons
import com.rork.uniquedetailingopsandroid.ui.theme.Metrics

/** The root sections of the app. Each role gets its own subset. */
enum class AppTab(private val tr: Tr, val icon: ImageVector) {
    TODAY(Tr("Šiandien", "Today", "Сегодня"), UMIcons.Today),
    ORDERS(Tr("Užsakymai", "Orders", "Заказы"), UMIcons.Orders),
    // A client is a record we hold, the team is a group of people: the two must
    // never share a silhouette in the bar.
    CLIENTS(Tr("Klientai", "Clients", "Клиенты"), UMIcons.Clients),
    TEAM(Tr("Komanda", "Team", "Команда"), UMIcons.Team),
    STUDIO(Tr("Studija", "Studio", "Студия"), UMIcons.Studio);

    val title: String get() = tr.value

    companion object {
        fun forRole(role: StaffRole): List<AppTab> = when (role) {
            StaffRole.MASTER -> listOf(TODAY, ORDERS, TEAM, STUDIO)
            else -> entries.toList()
        }
    }
}

/**
 * The width at which a tablet stops being a large phone.
 *
 * Past this, the navigation moves to a permanent left rail: a bottom bar on a
 * 10" tablet held in landscape puts the primary navigation at the far edge of
 * the person's reach, and wastes the width that makes a tablet worth carrying.
 * It is always a WIDTH decision, never a device check, so split-screen and a
 * folded foldable stay correct.
 */
val WideLayoutBreakpoint: Dp = 720.dp

/* -------------------------------------------------------------------------- */
/* Navigation                                                                 */
/* -------------------------------------------------------------------------- */

/**
 * Custom bottom navigation, drawn by the app rather than the system bar, so
 * placement and styling stay identical to iOS and the web build.
 *
 * The selected item is marked by a pill that physically slides between tabs —
 * the movement is what tells the eye where it came from, which a colour swap
 * alone cannot do.
 */
@Composable
fun BottomTabBar(
    tabs: List<AppTab>,
    selection: AppTab,
    modifier: Modifier = Modifier,
    onSelect: (AppTab) -> Unit,
) {
    val haptics = rememberHaptics()
    Column(
        modifier
            .fillMaxWidth()
            .background(Brand.colors.surface),
    ) {
        Box(
            Modifier
                .fillMaxWidth()
                .height(1.dp)
                .background(Brand.colors.divider),
        )
        Row(
            Modifier
                .fillMaxWidth()
                .windowInsetsPadding(WindowInsets.navigationBars)
                .padding(start = 10.dp, end = 10.dp, top = 8.dp, bottom = 4.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            tabs.forEach { tab ->
                TabItem(
                    tab = tab,
                    isActive = tab == selection,
                    modifier = Modifier.weight(1f),
                ) {
                    if (tab != selection) haptics.select()
                    onSelect(tab)
                }
            }
        }
    }
}

@Composable
private fun TabItem(
    tab: AppTab,
    isActive: Boolean,
    modifier: Modifier = Modifier,
    onSelect: () -> Unit,
) {
    val tint by animateColorAsState(
        targetValue = if (isActive) Brand.colors.accent else Brand.colors.textSecondary,
        label = "tabTint",
    )
    // The icon lifts a little when its section opens: a small, fast, physical
    // confirmation that the tap landed.
    val lift by animateFloatAsState(
        targetValue = if (isActive) 1.08f else 1f,
        animationSpec = spring(dampingRatio = Spring.DampingRatioMediumBouncy, stiffness = 620f),
        label = "tabLift",
    )
    val highlight by animateColorAsState(
        targetValue = if (isActive) Brand.colors.surfaceElevated else Color.Transparent,
        label = "tabHighlight",
    )

    Column(
        modifier
            // A minimum, not a fixed height: a fixed one crops the label
            // outright at larger system text sizes.
            .defaultMinSize(minHeight = Metrics.minTouchTarget)
            .clip(RoundedCornerShape(14.dp))
            .background(highlight)
            .pressable(onClick = onSelect)
            .padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(
            tab.icon,
            contentDescription = tab.title,
            tint = tint,
            modifier = Modifier
                .size(19.dp)
                .scale(lift),
        )
        Text(
            text = tab.title,
            fontSize = 11.sp,
            fontWeight = if (isActive) FontWeight.SemiBold else FontWeight.Medium,
            color = tint,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/**
 * The tablet's navigation: a permanent left rail with the wordmark above it.
 *
 * This is not the bottom bar turned sideways. It shows the studio's mark, keeps
 * every section one press away without covering content, and leaves the full
 * width of the screen for the work itself.
 */
@Composable
fun NavigationRail(
    tabs: List<AppTab>,
    selection: AppTab,
    modifier: Modifier = Modifier,
    onSelect: (AppTab) -> Unit,
) {
    val haptics = rememberHaptics()
    Row(modifier.fillMaxHeight()) {
        Column(
            Modifier
                .width(104.dp)
                .fillMaxHeight()
                .background(Brand.colors.surface)
                .windowInsetsPadding(WindowInsets.statusBars)
                .padding(vertical = 14.dp, horizontal = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            BrandMark(modifier = Modifier.padding(bottom = 14.dp))
            tabs.forEach { tab ->
                RailItem(tab = tab, isActive = tab == selection) {
                    if (tab != selection) haptics.select()
                    onSelect(tab)
                }
            }
        }
        Box(
            Modifier
                .width(1.dp)
                .fillMaxHeight()
                .background(Brand.colors.divider),
        )
    }
}

@Composable
private fun RailItem(tab: AppTab, isActive: Boolean, onSelect: () -> Unit) {
    val tint by animateColorAsState(
        targetValue = if (isActive) Brand.colors.accent else Brand.colors.textSecondary,
        label = "railTint",
    )
    val highlight by animateColorAsState(
        targetValue = if (isActive) Brand.colors.surfaceElevated else Color.Transparent,
        label = "railHighlight",
    )
    // The crimson marker grows from nothing rather than blinking on, so the eye
    // follows it from the previous section to this one.
    val markerHeight by animateDpAsState(
        targetValue = if (isActive) 22.dp else 0.dp,
        animationSpec = spring(dampingRatio = 0.75f, stiffness = 500f),
        label = "railMarker",
    )

    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier
                .width(3.dp)
                .height(markerHeight)
                .clip(CircleShape)
                .background(Brand.colors.accent),
        )
        Spacer(Modifier.width(5.dp))
        Column(
            Modifier
                .width(80.dp)
                .defaultMinSize(minHeight = 56.dp)
                .clip(RoundedCornerShape(14.dp))
                .background(highlight)
                .pressable(onClick = onSelect)
                .padding(vertical = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(5.dp),
        ) {
            Icon(
                tab.icon,
                contentDescription = tab.title,
                tint = tint,
                modifier = Modifier.size(21.dp),
            )
            Text(
                text = tab.title,
                fontSize = 11.sp,
                fontWeight = if (isActive) FontWeight.SemiBold else FontWeight.Medium,
                color = tint,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Screens                                                                    */
/* -------------------------------------------------------------------------- */

/** True while the floating Senis button sits over the current screen. */
val LocalAssistantInset = androidx.compose.runtime.staticCompositionLocalOf { false }

/**
 * Every screen is built from this: a header, a scrolling body capped to a
 * readable measure, and an optional action bar.
 *
 * The action bar is a sibling of the scroll area, never an overlay with
 * hand-tuned padding — Compose reserves its height, so the last row can never
 * end up underneath it.
 *
 * On a tablet the body is capped rather than run edge to edge: a line of text
 * spanning a 10" screen is unreadable, so the measure holds and the content
 * centres. Screens that genuinely need the width opt in with `wide`.
 */
@Composable
fun Screen(
    title: String,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    toolbar: (@Composable () -> Unit)? = null,
    actionBar: (@Composable () -> Unit)? = null,
    wide: Boolean = false,
    /** Replaces the visible title (e.g. a view switcher). */
    lead: (@Composable () -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(
        modifier
            .fillMaxSize()
            .background(Brand.colors.canvas),
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .windowInsetsPadding(WindowInsets.statusBars)
                .padding(horizontal = Metrics.gutter, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (lead != null) {
                Box(Modifier.weight(1f).padding(end = 8.dp)) { lead() }
            } else Column(Modifier.weight(1f)) {
                Text(
                    text = title,
                    fontSize = 22.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.4).sp,
                    color = Brand.colors.textPrimary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                if (subtitle != null) {
                    Text(
                        text = subtitle,
                        fontSize = 12.sp,
                        color = Brand.colors.textSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            toolbar?.invoke()
        }

        val fabInset = LocalAssistantInset.current
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val measure = if (wide) 1100.dp else 820.dp
            Column(
                Modifier
                    .widthIn(max = measure)
                    .align(Alignment.TopCenter)
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = Metrics.gutter)
                    .padding(top = 4.dp, bottom = if (fabInset && actionBar == null) 84.dp else 16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                content = content,
            )
        }

        if (actionBar != null) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(Brand.colors.canvas)
                    .padding(horizontal = Metrics.gutter, vertical = 10.dp)
                    // Leave the corner to the floating Senis button.
                    .padding(end = if (fabInset) 68.dp else 0.dp),
            ) {
                actionBar()
            }
        }
    }
}

/** A pushed detail view: back affordance in place of the section title. */
@Composable
fun DetailScreen(
    title: String,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    toolbar: (@Composable () -> Unit)? = null,
    actionBar: (@Composable () -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(
        modifier
            .fillMaxSize()
            .background(Brand.colors.canvas),
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .windowInsetsPadding(WindowInsets.statusBars)
                .padding(horizontal = 6.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                Modifier
                    .size(Metrics.minTouchTarget)
                    .clip(CircleShape)
                    .pressable(onClick = onBack),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    Icons.AutoMirrored.Filled.ArrowBack,
                    contentDescription = L10n.t("Atgal", "Back", "Назад"),
                    tint = Brand.colors.accent,
                    modifier = Modifier.size(22.dp),
                )
            }
            Column(Modifier.weight(1f)) {
                Text(
                    text = title,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.Bold,
                    color = Brand.colors.textPrimary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                if (subtitle != null) {
                    Text(
                        text = subtitle,
                        fontSize = 12.sp,
                        color = Brand.colors.textSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            toolbar?.invoke()
            Spacer(Modifier.width(6.dp))
        }

        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            Column(
                Modifier
                    .widthIn(max = 820.dp)
                    .align(Alignment.TopCenter)
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = Metrics.gutter)
                    .padding(top = 4.dp, bottom = 16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                content = content,
            )
        }

        if (actionBar != null) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(Brand.colors.canvas)
                    .windowInsetsPadding(WindowInsets.navigationBars)
                    .padding(horizontal = Metrics.gutter, vertical = 10.dp),
            ) {
                actionBar()
            }
        }
    }
}

/** Modal sheet with the studio's own chrome. */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun BrandSheet(
    title: String,
    onDismiss: () -> Unit,
    dismissible: Boolean = true,
    content: @Composable ColumnScope.() -> Unit,
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(
        onDismissRequest = { if (dismissible) onDismiss() },
        sheetState = sheetState,
        containerColor = Brand.colors.surface,
        contentColor = Brand.colors.textPrimary,
        dragHandle = null,
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .padding(start = Metrics.gutter, end = 6.dp, top = 12.dp, bottom = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = title,
                fontSize = 17.sp,
                fontWeight = FontWeight.Bold,
                color = Brand.colors.textPrimary,
                modifier = Modifier.weight(1f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (dismissible) {
                Box(
                    Modifier
                        .size(Metrics.minTouchTarget)
                        .clip(CircleShape)
                        .pressable(onClick = onDismiss),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        Icons.Filled.Close,
                        contentDescription = L10n.t("Uždaryti", "Close", "Закрыть"),
                        tint = Brand.colors.textSecondary,
                        modifier = Modifier.size(20.dp),
                    )
                }
            }
        }
        RowDivider()
        Column(
            Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .windowInsetsPadding(WindowInsets.navigationBars)
                .padding(Metrics.gutter),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            content = content,
        )
    }
}

/* -------------------------------------------------------------------------- */
/* Adaptive list                                                              */
/* -------------------------------------------------------------------------- */

/**
 * A list that becomes two columns once there is room for two.
 *
 * On a tablet a single column of full-width cards is the clearest sign of a
 * phone layout that was stretched: the cards grow to 900dp wide while the
 * person still scrolls through the same handful of them. Two columns halve the
 * scrolling and use the width the tablet was bought for.
 *
 * Rows are built in pairs rather than with a LazyVerticalGrid because the caller
 * is already inside a vertical scroll — nesting a lazy grid there would crash.
 */
@Composable
fun <T> AdaptiveGrid(
    items: List<T>,
    modifier: Modifier = Modifier,
    spacing: Dp = 12.dp,
    itemContent: @Composable (T) -> Unit,
) {
    BoxWithConstraints(modifier.fillMaxWidth()) {
        val columns = if (maxWidth >= WideLayoutBreakpoint) 2 else 1
        Column(verticalArrangement = Arrangement.spacedBy(spacing)) {
            items.chunked(columns).forEach { row ->
                if (columns == 1) {
                    itemContent(row.first())
                } else {
                    Row(horizontalArrangement = Arrangement.spacedBy(spacing)) {
                        row.forEach { item ->
                            Box(Modifier.weight(1f)) { itemContent(item) }
                        }
                        // Keeps a lone card on the final row at column width
                        // instead of letting it stretch across both.
                        if (row.size < columns) {
                            repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                        }
                    }
                }
            }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Loading                                                                    */
/* -------------------------------------------------------------------------- */

/**
 * Loading looks like the shape of the content that is about to arrive, never a
 * spinner on an empty screen.
 */
@Composable
fun SkeletonBlock(
    modifier: Modifier = Modifier,
    height: Dp = 14.dp,
    fraction: Float = 1f,
) {
    val alpha by animateFloatAsState(
        targetValue = 0.6f,
        animationSpec = spring(stiffness = Spring.StiffnessVeryLow),
        label = "skeleton",
    )
    Box(
        modifier
            .fillMaxWidth(fraction)
            .height(height)
            .clip(RoundedCornerShape(6.dp))
            .alpha(alpha)
            .background(Brand.colors.surfaceElevated),
    )
}
