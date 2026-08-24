package com.roadguard.tw.data.model

data class TwoStageTurn(
    val id: String,
    val latitude: Double,
    val longitude: Double,
    val roadName: String? = null,
    val instructionZh: String? = null,
    val instructionEn: String? = null
)

data class AlertHistoryItem(
    val id: String,
    val title: String,
    val message: String,
    val distanceMeters: Double,
    val timestampMs: Long,
    val isSpeeding: Boolean = false
)
