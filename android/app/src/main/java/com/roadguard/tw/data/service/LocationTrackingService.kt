package com.roadguard.tw.data.service

import android.app.Notification
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import com.google.android.gms.location.*
import com.roadguard.tw.R
import com.roadguard.tw.RoadGuardApp
import com.roadguard.tw.data.model.GpsQuality
import com.roadguard.tw.data.model.LocationFix
import com.roadguard.tw.ui.MainActivity

class LocationTrackingService : Service() {

    private lateinit var fusedClient: FusedLocationProviderClient
    private var callback: LocationCallback? = null

    override fun onCreate() {
        super.onCreate()
        fusedClient = LocationServices.getFusedLocationProviderClient(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopTracking()
                stopSelf()
                return START_NOT_STICKY
            }
            else -> startTracking()
        }
        return START_STICKY
    }

    private fun startTracking() {
        startForeground(NOTIF_ID, buildNotification())

        val request = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 1000L)
            .setMinUpdateIntervalMillis(500L)
            .setMinUpdateDistanceMeters(3f)
            .build()

        callback = object : LocationCallback() {
            override fun onLocationResult(result: LocationResult) {
                val loc = result.lastLocation ?: return
                val speedKmh = if (loc.hasSpeed()) loc.speed * 3.6f else 0f
                val accuracy = loc.accuracy
                val quality = qualityFromAccuracy(accuracy)

                if (quality == GpsQuality.UNUSABLE) return

                val fix = LocationFix(
                    latitude = loc.latitude,
                    longitude = loc.longitude,
                    speedKmh = speedKmh,
                    accuracy = accuracy,
                    heading = if (loc.hasBearing()) loc.bearing else null,
                    quality = quality
                )
                LocationBus.emit(fix)
            }
        }

        try {
            fusedClient.requestLocationUpdates(
                request,
                callback!!,
                Looper.getMainLooper()
            )
        } catch (_: SecurityException) {
            stopSelf()
        }
    }

    private fun stopTracking() {
        callback?.let { fusedClient.removeLocationUpdates(it) }
        callback = null
        stopForeground(STOP_FOREGROUND_REMOVE)
    }

    private fun buildNotification(): Notification {
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, RoadGuardApp.CHANNEL_ALERTS)
            .setContentTitle(getString(R.string.app_name))
            .setContentText(getString(R.string.tracking_notification))
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setContentIntent(open)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()
    }

    override fun onDestroy() {
        stopTracking()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        const val ACTION_STOP = "com.roadguard.tw.STOP_TRACKING"
        private const val NOTIF_ID = 888

        fun qualityFromAccuracy(accuracy: Float): GpsQuality = when {
            accuracy < 8f -> GpsQuality.EXCELLENT
            accuracy < 15f -> GpsQuality.GOOD
            accuracy < 30f -> GpsQuality.FAIR
            accuracy < 50f -> GpsQuality.POOR
            else -> GpsQuality.UNUSABLE
        }
    }
}

object LocationBus {
    private val listeners = mutableListOf<(LocationFix) -> Unit>()

    @Synchronized
    fun subscribe(listener: (LocationFix) -> Unit) {
        listeners.add(listener)
    }

    @Synchronized
    fun unsubscribe(listener: (LocationFix) -> Unit) {
        listeners.remove(listener)
    }

    @Synchronized
    fun emit(fix: LocationFix) {
        listeners.toList().forEach { it(fix) }
    }
}
