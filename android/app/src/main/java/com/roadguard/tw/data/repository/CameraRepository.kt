package com.roadguard.tw.data.repository

import android.content.Context
import com.roadguard.tw.data.model.CameraPoint
import com.roadguard.tw.data.model.TwoStageTurn
import com.roadguard.tw.data.service.CameraDataLoader
import com.roadguard.tw.data.service.TwoStageTurnLoader

object CameraRepository {
    @Volatile
    private var cameras: List<CameraPoint> = emptyList()

    @Volatile
    private var turns: List<TwoStageTurn> = emptyList()

    fun load(context: Context) {
        if (cameras.isEmpty()) {
            cameras = CameraDataLoader.loadFromAssets(context)
        }
        if (turns.isEmpty()) {
            turns = TwoStageTurnLoader.loadFromAssets(context)
        }
    }

    fun setCameras(list: List<CameraPoint>) {
        cameras = list
    }

    fun cameras(): List<CameraPoint> = cameras

    fun turns(): List<TwoStageTurn> = turns
}
