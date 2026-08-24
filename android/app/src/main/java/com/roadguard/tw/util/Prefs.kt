package com.roadguard.tw.util

import android.content.Context
import android.content.SharedPreferences

object Prefs {
    private lateinit var prefs: SharedPreferences

    private const val PREFS_NAME = "roadguard_tw_prefs"
    private const val KEY_DARK = "dark_mode"
    private const val KEY_NIGHT = "night_mode"
    private const val KEY_LANG = "language"
    private const val KEY_VEHICLE = "vehicle_type"
    private const val KEY_ALERT_DIST = "alert_distance"
    private const val KEY_VOICE = "voice_enabled"
    private const val KEY_PERM_DONE = "permission_done"

    fun init(context: Context) {
        prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    var darkMode: Boolean
        get() = prefs.getBoolean(KEY_DARK, true)
        set(v) = prefs.edit().putBoolean(KEY_DARK, v).apply()

    var nightMode: Boolean
        get() = prefs.getBoolean(KEY_NIGHT, false)
        set(v) = prefs.edit().putBoolean(KEY_NIGHT, v).apply()

    var language: String
        get() = prefs.getString(KEY_LANG, "zh") ?: "zh"
        set(v) = prefs.edit().putString(KEY_LANG, v).apply()

    var vehicleType: String
        get() = prefs.getString(KEY_VEHICLE, "scooter") ?: "scooter"
        set(v) = prefs.edit().putString(KEY_VEHICLE, v).apply()

    var alertDistance: Float
        get() = prefs.getFloat(KEY_ALERT_DIST, 300f)
        set(v) = prefs.edit().putFloat(KEY_ALERT_DIST, v).apply()

    var voiceEnabled: Boolean
        get() = prefs.getBoolean(KEY_VOICE, true)
        set(v) = prefs.edit().putBoolean(KEY_VOICE, v).apply()

    var permissionDone: Boolean
        get() = prefs.getBoolean(KEY_PERM_DONE, false)
        set(v) = prefs.edit().putBoolean(KEY_PERM_DONE, v).apply()
}
