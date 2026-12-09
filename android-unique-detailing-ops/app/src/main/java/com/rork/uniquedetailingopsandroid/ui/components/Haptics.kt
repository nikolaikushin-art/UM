package com.rork.uniquedetailingopsandroid.ui.components

import android.view.HapticFeedbackConstants
import android.view.View
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalView

/**
 * Physical feedback for the studio's own controls.
 *
 * The app draws its own navigation and buttons rather than using Material's, so
 * it also has to supply the feedback the platform would otherwise give for free.
 * A master wearing nitrile gloves in a loud bay often cannot tell a tap
 * registered from the screen alone — the tick in the frame is the confirmation.
 *
 * The View API is used rather than Compose's `LocalHapticFeedback` because it
 * exposes the distinct, correct constants for these three cases and honours the
 * system's "touch vibration" switch automatically.
 */
class Haptics(private val view: View) {
    /** Selection moved: a tab, a filter, a segment. The lightest tick there is. */
    fun select() {
        view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
    }

    /** A committed action: a button that changed something. */
    fun confirm() {
        view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
    }

    /** A refusal or a failure — distinctly heavier, so it is never mistaken. */
    fun reject() {
        view.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
    }
}

@Composable
fun rememberHaptics(): Haptics {
    val view = LocalView.current
    return remember(view) { Haptics(view) }
}
