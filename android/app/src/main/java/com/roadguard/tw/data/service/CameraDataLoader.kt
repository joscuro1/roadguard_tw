package com.roadguard.tw.data.service

import android.content.Context
import com.roadguard.tw.data.model.CameraPoint
import com.roadguard.tw.data.model.CameraType
import org.json.JSONArray

object CameraDataLoader {

    fun loadFromAssets(context: Context): List<CameraPoint> {
        try {
            val json = context.assets.open("data/sample_cameras.json")
                .bufferedReader().use { it.readText() }
            val fromJson = parseJson(json)
            if (fromJson.isNotEmpty()) return fromJson
        } catch (_: Exception) { }

        try {
            val csv = context.assets.open("data/sample_cameras.csv")
                .bufferedReader().use { it.readText() }
            return parseCsv(csv)
        } catch (_: Exception) { }

        return sampleFallback()
    }

    fun parseJson(json: String): List<CameraPoint> {
        val arr = JSONArray(json)
        val list = mutableListOf<CameraPoint>()
        for (i in 0 until arr.length()) {
            val o = arr.getJSONObject(i)
            list.add(
                CameraPoint(
                    id = o.optString("id", "cam_$i"),
                    latitude = o.optDouble("lat", o.optDouble("latitude")),
                    longitude = o.optDouble("lng", o.optDouble("longitude")),
                    type = parseType(o.optString("type", "fixed")),
                    speedLimit = o.optInt("speedLimit").takeIf { o.has("speedLimit") },
                    roadName = o.optString("roadName").ifBlank { null },
                    description = o.optString("description").ifBlank { null },
                    isBidirectional = o.optBoolean("bidirectional", true),
                    directionDegrees = if (o.has("direction")) o.optDouble("direction") else null
                )
            )
        }
        return list
    }

    fun parseCsv(csv: String): List<CameraPoint> {
        val lines = csv.trim().lines().filter { it.isNotBlank() }
        if (lines.size < 2) return emptyList()
        val header = lines[0].lowercase().split(",").map { it.trim() }
        fun idx(name: String, fallback: Int) =
            header.indexOf(name).let { if (it >= 0) it else fallback }

        val idI = idx("id", 0)
        val latI = idx("lat", 1)
        val lngI = header.indexOf("lng").let {
            if (it >= 0) it else header.indexOf("lon").let { j -> if (j >= 0) j else 2 }
        }
        val typeI = idx("type", 3)
        val limitI = idx("speedlimit", 4)
        val roadI = idx("roadname", 5)
        val descI = idx("description", 6)
        val biI = idx("bidirectional", 7)
        val dirI = idx("direction", 8)

        val list = mutableListOf<CameraPoint>()
        for (i in 1 until lines.size) {
            val cols = lines[i].split(",")
            if (cols.size < 4) continue
            fun col(i: Int) = cols.getOrNull(i)?.trim().orEmpty()
            val lat = col(latI).toDoubleOrNull() ?: continue
            val lng = col(lngI).toDoubleOrNull() ?: continue
            list.add(
                CameraPoint(
                    id = col(idI).ifBlank { "cam_$i" },
                    latitude = lat,
                    longitude = lng,
                    type = parseType(col(typeI)),
                    speedLimit = col(limitI).toIntOrNull(),
                    roadName = col(roadI).ifBlank { null },
                    description = col(descI).ifBlank { null },
                    isBidirectional = col(biI).lowercase() != "false",
                    directionDegrees = col(dirI).toDoubleOrNull()
                )
            )
        }
        return list
    }

    private fun parseType(s: String): CameraType = when (s.lowercase()) {
        "mobile" -> CameraType.MOBILE
        "section" -> CameraType.SECTION
        "red_light", "redlight" -> CameraType.RED_LIGHT
        "tech_enforcement", "tech" -> CameraType.TECH_ENFORCEMENT
        "noise" -> CameraType.NOISE
        else -> CameraType.FIXED
    }

    private fun sampleFallback() = listOf(
        CameraPoint("cam_001", 25.0478, 121.5170, CameraType.FIXED, 50, "Zhongxiao East Rd"),
        CameraPoint("cam_002", 25.0410, 121.5450, CameraType.SECTION, 60, "Renai Rd"),
        CameraPoint("cam_003", 25.0330, 121.5654, CameraType.RED_LIGHT, 50, "Xinyi Intersection")
    )
}
