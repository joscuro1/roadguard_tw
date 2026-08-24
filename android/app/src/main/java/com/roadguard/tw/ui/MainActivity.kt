package com.roadguard.tw.ui

import android.os.Bundle
import androidx.appcompat.app.AppCompatActivity
import androidx.fragment.app.Fragment
import com.roadguard.tw.R
import com.roadguard.tw.databinding.ActivityMainBinding
import com.roadguard.tw.ui.alerts.AlertsFragment
import com.roadguard.tw.ui.home.HomeFragment
import com.roadguard.tw.ui.map.MapFragment
import com.roadguard.tw.ui.settings.SettingsFragment

class MainActivity : AppCompatActivity() {

    private lateinit var binding: ActivityMainBinding

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        binding = ActivityMainBinding.inflate(layoutInflater)
        setContentView(binding.root)

        if (savedInstanceState == null) {
            switchTo(HomeFragment())
        }

        binding.bottomNav.setOnItemSelectedListener { item ->
            when (item.itemId) {
                R.id.nav_drive -> switchTo(HomeFragment())
                R.id.nav_map -> switchTo(MapFragment())
                R.id.nav_alerts -> switchTo(AlertsFragment())
                R.id.nav_settings -> switchTo(SettingsFragment())
            }
            true
        }
    }

    private fun switchTo(fragment: Fragment) {
        supportFragmentManager.beginTransaction()
            .replace(R.id.fragment_container, fragment)
            .commit()
    }
}
