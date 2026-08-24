package com.roadguard.tw.data.model

enum class CameraType {
    FIXED, MOBILE, SECTION, RED_LIGHT, TECH_ENFORCEMENT, NOISE, OTHER
}

data class CameraPoint(
    val id: String,
    val latitude: Double,
    val longitude: Double,
    val type: CameraType = CameraType.FIXED,
    val speedLimit: Int? = null,
    val roadName: String? = null,
    val description: String? = null,
    val isBidirectional: Boolean = true,
    val directionDegrees: Double? = null
)

data class AlertEvent(
    val id: String,
    val title: String,
    val message: String,
    val distanceMeters: Double,
    val speedLimit: Int? = null,
    val isSpeeding: Boolean = false,
    val camera: CameraPoint? = null
)

enum class GpsQuality {
    EXCELLENT, GOOD, FAIR, POOR, UNUSABLE
}

data class LocationFix(
    val latitude: Double,
    val longitude: Double,
    val speedKmh: Float,
    val accuracy: Float,
    val heading: Float? = null,
    val quality: GpsQuality = GpsQuality.UNUSABLE
) {
    val canUseForAlerts: Boolean
        get() = quality == GpsQuality.EXCELLENT ||
            quality == GpsQuality.GOOD ||
            quality == GpsQuality.FAIR
}
