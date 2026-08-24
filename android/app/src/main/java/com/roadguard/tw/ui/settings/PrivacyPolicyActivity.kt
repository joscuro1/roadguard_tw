package com.roadguard.tw.ui.settings

import android.os.Bundle
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import com.roadguard.tw.R

class PrivacyPolicyActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val tv = TextView(this).apply {
            setPadding(48, 48, 48, 48)
            textSize = 14f
            text = """
                RoadGuard TW Privacy Policy
                Last updated: August 24, 2026

                Summary
                RoadGuard TW is privacy-first. No account is required. Location and driving data stay on your device.

                1. Data on your device
                • GPS location and speed
                • Camera database (local)
                • App settings
                • Alert history (local)

                2. What we do NOT collect
                • No account or login
                • No name, email, or phone
                • No sale of personal data

                3. Permissions
                • Location – for speed display and camera alerts
                • Notifications – optional background alerts

                4. Storage
                All data is stored locally. Uninstall the app to delete it.

                5. Contact
                Use the support channels listed in the app or store listing.
            """.trimIndent()
        }
        setContentView(tv)
        supportActionBar?.setDisplayHomeAsUpEnabled(true)
        title = getString(R.string.privacy_policy)
    }

    override fun onSupportNavigateUp(): Boolean {
        finish()
        return true
    }
}
