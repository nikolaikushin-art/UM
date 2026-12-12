package com.rork.uniquedetailingopsandroid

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

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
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
