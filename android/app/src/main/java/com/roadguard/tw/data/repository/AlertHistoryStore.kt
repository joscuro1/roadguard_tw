package com.roadguard.tw.data.repository

import com.roadguard.tw.data.model.AlertEvent
import com.roadguard.tw.data.model.AlertHistoryItem

object AlertHistoryStore {
    private const val MAX = 100
    private val items = mutableListOf<AlertHistoryItem>()
    private val seenRecently = mutableMapOf<String, Long>()

    @Synchronized
    fun addFromAlerts(alerts: List<AlertEvent>) {
        val now = System.currentTimeMillis()
        for (a in alerts) {
            val last = seenRecently[a.id] ?: 0L
            if (now - last < 30_000) continue
            seenRecently[a.id] = now
            items.add(
                0,
                AlertHistoryItem(
                    id = "${a.id}_$now",
                    title = a.title,
                    message = a.message,
                    distanceMeters = a.distanceMeters,
                    timestampMs = now,
                    isSpeeding = a.isSpeeding
                )
            )
        }
        while (items.size > MAX) items.removeAt(items.lastIndex)
    }

    @Synchronized
    fun all(): List<AlertHistoryItem> = items.toList()

    @Synchronized
    fun clear() {
        items.clear()
        seenRecently.clear()
    }
}
