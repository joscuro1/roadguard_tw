package com.roadguard.tw.ui.settings

import android.os.Bundle
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import com.roadguard.tw.R

class DonationActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val tv = TextView(this).apply {
            setPadding(48, 48, 48, 48)
            textSize = 15f
            text = """
                Support RoadGuard TW

                Keep the app free. No account, data stays on your device.

                Your support helps with:
                • Camera database updates
                • New features & bug fixes
                • Keeping the app private

                Ways to donate (update links before release):
                • PayPal
                • Buy Me a Coffee
                • Bank transfer

                Donations are voluntary. The app stays fully usable for free.

                Thank you
            """.trimIndent()
        }
        setContentView(tv)
        supportActionBar?.setDisplayHomeAsUpEnabled(true)
        title = getString(R.string.donate)
    }

    override fun onSupportNavigateUp(): Boolean {
        finish()
        return true
    }
}
