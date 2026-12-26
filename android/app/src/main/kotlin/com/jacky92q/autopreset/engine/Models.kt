package com.jacky92q.autopreset.engine

import org.json.JSONArray
import org.json.JSONObject

/** 특정 시점의 기기 상태. 알 수 없는 값은 null 이며, 해당 조건은 만족하지 않은 것으로 봅니다. */
data class Snapshot(
    val lux: Float? = null,
    val battery: Int? = null,
    val charging: Boolean = false,
    val foregroundApp: String? = null,
    val minuteOfDay: Int = 0,
    /** 1=월 ... 7=일 */
    val dayOfWeek: Int = 1,
)

data class LightCondition(val min: Double?, val max: Double?)

data class BatteryCondition(val min: Int?, val max: Int?, val charging: Boolean?)

data class TimeCondition(val start: Int, val end: Int, val days: Set<Int>)

data class Preset(
    val id: String,
    val name: String,
    val enabled: Boolean,
    val priority: Int,
    val restore: Boolean,
    val light: LightCondition? = null,
    val battery: BatteryCondition? = null,
    val apps: Set<String>? = null,
    val time: TimeCondition? = null,
    val actions: JSONObject = JSONObject(),
) {
    companion object {
        fun listFromJson(json: String): List<Preset> {
            val array = JSONArray(json)
            return (0 until array.length()).map { fromJson(array.getJSONObject(it)) }
        }

        private fun fromJson(o: JSONObject): Preset {
            val c = o.optJSONObject("conditions") ?: JSONObject()
            return Preset(
                id = o.getString("id"),
                name = o.optString("name"),
                enabled = o.optBoolean("enabled", true),
                priority = o.optInt("priority"),
                restore = o.optBoolean("restore", true),
                light = c.optJSONObject("light")?.let {
                    LightCondition(it.doubleOrNull("min"), it.doubleOrNull("max"))
                },
                battery = c.optJSONObject("battery")?.let {
                    BatteryCondition(
                        it.doubleOrNull("min")?.toInt(),
                        it.doubleOrNull("max")?.toInt(),
                        if (it.has("charging") && !it.isNull("charging")) it.getBoolean("charging") else null,
                    )
                },
                apps = c.optJSONObject("apps")?.optJSONArray("packages")?.let { a ->
                    (0 until a.length()).map { a.getString(it) }.toSet()
                },
                time = c.optJSONObject("time")?.let { t ->
                    val days = t.optJSONArray("days") ?: JSONArray()
                    TimeCondition(
                        t.getInt("start"),
                        t.getInt("end"),
                        (0 until days.length()).map { days.getInt(it) }.toSet(),
                    )
                },
                actions = o.optJSONObject("actions") ?: JSONObject(),
            )
        }

        private fun JSONObject.doubleOrNull(key: String): Double? =
            if (has(key) && !isNull(key)) getDouble(key) else null
    }
}
