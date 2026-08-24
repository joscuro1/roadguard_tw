package com.roadguard.tw.data.service

import android.content.Context
import com.roadguard.tw.data.model.TwoStageTurn
import org.json.JSONArray

object TwoStageTurnLoader {
    fun loadFromAssets(context: Context): List<TwoStageTurn> {
        return try {
            val json = context.assets.open("data/sample_two_stage_turns.json")
                .bufferedReader().use { it.readText() }
            parse(json)
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun parse(json: String): List<TwoStageTurn> {
        val arr = JSONArray(json)
        val list = mutableListOf<TwoStageTurn>()
        for (i in 0 until arr.length()) {
            val o = arr.getJSONObject(i)
            list.add(
                TwoStageTurn(
                    id = o.optString("id", "tst_$i"),
                    latitude = o.optDouble("lat", o.optDouble("latitude")),
                    longitude = o.optDouble("lng", o.optDouble("longitude")),
                    roadName = o.optString("roadName").ifBlank { null },
                    instructionZh = o.optString("instructionZh", o.optString("instruction_zh")).ifBlank { null },
                    instructionEn = o.optString("instructionEn", o.optString("instruction_en")).ifBlank { null }
                )
            )
        }
        return list
    }
}
