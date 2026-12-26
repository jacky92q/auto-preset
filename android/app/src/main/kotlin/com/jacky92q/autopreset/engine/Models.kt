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
    /** 값이 몇 가지로 정해진 상태(fold, audio, orientation, network 등). */
    val states: Map<String, String> = emptyMap(),
)

data class LightCondition(val min: Double?, val max: Double?)

data class BatteryCondition(val min: Int?, val max: Int?, val charging: Boolean?)

data class TimeCondition(val start: Int, val end: Int, val days: Set<Int>)

/** 모두 만족해야 하는(AND) 조건 묶음. */
data class Conditions(
    val light: LightCondition? = null,
    val battery: BatteryCondition? = null,
    val apps: Set<String>? = null,
    val time: TimeCondition? = null,
    /** 상태 이름 → 허용하는 값들. */
    val states: Map<String, Set<String>> = emptyMap(),
) {
    val isEmpty: Boolean
        get() = light == null && battery == null && apps == null && time == null && states.isEmpty()

    companion object {
        private val DETAILED = setOf("light", "battery", "apps", "time")

        fun fromJson(c: JSONObject) = Conditions(
            light = c.optJSONObject("light")?.let { LightCondition(it.doubleOrNull("min"), it.doubleOrNull("max")) },
            battery = c.optJSONObject("battery")?.let {
                BatteryCondition(
                    it.doubleOrNull("min")?.toInt(),
                    it.doubleOrNull("max")?.toInt(),
                    if (it.has("charging") && !it.isNull("charging")) it.getBoolean("charging") else null,
                )
            },
            apps = c.optJSONObject("apps")?.optJSONArray("packages")?.strings(),
            time = c.optJSONObject("time")?.let { t ->
                val days = t.optJSONArray("days") ?: JSONArray()
                TimeCondition(t.getInt("start"), t.getInt("end"), (0 until days.length()).map { days.getInt(it) }.toSet())
            },
            // 모르는 조건은 빈 집합이 되어 만족하지 않습니다(조건이 사라져 항상 적용되는 것을 막음).
            states = c.keys().asSequence().filter { it !in DETAILED }.associateWith {
                c.optJSONObject(it)?.optJSONArray("values")?.strings() ?: emptySet()
            },
        )

        private fun JSONArray.strings(): Set<String> = (0 until length()).map { getString(it) }.toSet()

        private fun JSONObject.doubleOrNull(key: String): Double? =
            if (has(key) && !isNull(key)) getDouble(key) else null
    }
}

/** 프리셋 안의 분기: 조건을 만족하면 기본 설정 위에 [actions] 를 덮어씁니다. */
data class Branch(val conditions: Conditions, val actions: JSONObject)

data class Preset(
    val id: String,
    val name: String,
    val enabled: Boolean,
    val priority: Int,
    val restore: Boolean,
    val conditions: Conditions = Conditions(),
    val actions: JSONObject = JSONObject(),
    val branches: List<Branch> = emptyList(),
    /** 적용 중 사용자가 바꾼 값을 프리셋에 반영. */
    val learn: Boolean = true,
) {
    /** 기본 설정에 [branch] 번째 분기를 덮어쓴 결과. */
    fun actionsFor(branch: Int): JSONObject {
        val override = branches.getOrNull(branch)?.actions ?: return actions
        val merged = JSONObject(actions.toString())
        override.keys().forEach { merged.put(it, override.get(it)) }
        return merged
    }

    val allConditions: List<Conditions> get() = listOf(conditions) + branches.map { it.conditions }

    companion object {
        fun listFromJson(json: String): List<Preset> {
            val array = JSONArray(json)
            return (0 until array.length()).map { fromJson(array.getJSONObject(it)) }
        }

        private fun fromJson(o: JSONObject): Preset {
            val branches = o.optJSONArray("branches") ?: JSONArray()
            return Preset(
                id = o.getString("id"),
                name = o.optString("name"),
                enabled = o.optBoolean("enabled", true),
                priority = o.optInt("priority"),
                restore = o.optBoolean("restore", true),
                learn = o.optBoolean("learn", true),
                conditions = Conditions.fromJson(o.optJSONObject("conditions") ?: JSONObject()),
                actions = o.optJSONObject("actions") ?: JSONObject(),
                branches = (0 until branches.length()).map {
                    val b = branches.getJSONObject(it)
                    Branch(
                        Conditions.fromJson(b.optJSONObject("conditions") ?: JSONObject()),
                        b.optJSONObject("actions") ?: JSONObject(),
                    )
                },
            )
        }
    }
}
