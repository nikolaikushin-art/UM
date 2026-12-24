package com.rork.uniquedetailingopsandroid

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import com.rork.uniquedetailingopsandroid.ui.navigation.AppNavigation
import com.rork.uniquedetailingopsandroid.ui.theme.AppTheme

/**
 * Debug-only screenshot mode, started by the "Android screenshots" workflow:
 * `am start --es uiScreen orders --es lang en`. Release builds ignore it.
 */
object UiScreenshots {
    var enabled = false
    var language: String = "lt"
    var screen: String = "today"
}

/**
 * Launcher shortcuts (touch and hold the app icon): new order, today, orders,
 * send the booking link. The chosen one waits here until the app is open.
 */
object QuickLaunch {
    const val EXTRA = "quickAction"
    val pending = kotlinx.coroutines.flow.MutableStateFlow<String?>(null)

    fun take(intent: Intent?) {
        intent?.getStringExtra(EXTRA)?.let { pending.value = it }
    }
}

class MainActivity : ComponentActivity() {
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        QuickLaunch.take(intent)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) QuickLaunch.take(intent)
        if (BuildConfig.DEBUG) intent?.getStringExtra("uiScreen")?.let { screen ->
            UiScreenshots.enabled = true
            UiScreenshots.screen = screen
            UiScreenshots.language = intent.getStringExtra("lang") ?: "lt"
        }
        enableEdgeToEdge()
        setContent {
            AppTheme {
                AppNavigation()
            }
        }
    }
}
