package com.mozika8.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.collectAsState
import androidx.core.content.ContextCompat
import com.mozika8.app.ui.MozikaApp
import com.mozika8.app.ui.MozikaTheme

class MainActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Store.init(this)
        Downloads.init(this)
        Cloud.init(this)
        Play.init(this)

        enableEdgeToEdge()

        if (Build.VERSION.SDK_INT >= 33) {
            if (ContextCompat.checkSelfPermission(
                    this, Manifest.permission.POST_NOTIFICATIONS
                ) != PackageManager.PERMISSION_GRANTED
            ) {
                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 101)
            }
        }
        if (Build.VERSION.SDK_INT <= 28) {
            if (ContextCompat.checkSelfPermission(
                    this, Manifest.permission.WRITE_EXTERNAL_STORAGE
                ) != PackageManager.PERMISSION_GRANTED
            ) {
                requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), 102)
            }
        }

        handleIntent(intent)

        setContent {
            val prefs = Store.prefs.collectAsState()
            MozikaTheme(theme = prefs.value.theme) {
                MozikaApp()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        val data = intent?.data ?: return
        if (data.scheme == "mozika8") {
            Cloud.handleRedirect(this, intent)
            return
        }
        if (intent.action == Intent.ACTION_VIEW &&
            (data.scheme == "content" || data.scheme == "file")
        ) {
            Thread { Downloads.importLocal(this, listOf(data)) }.start()
        }
    }
}
