package com.jacky92q.autopreset.engine

import org.json.JSONObject

/**
 * 액션 JSON 을 "설정 그룹" 단위로 나눕니다. 벨소리 모드와 벨/알림 음량은 서로 영향을 주므로
 * 하나의 그룹(sound)으로 저장하고 복원합니다.
 */
object ActionGroups {
    const val SOUND = "sound"

    fun from(actions: JSONObject): LinkedHashMap<String, JSONObject> {
        val result = LinkedHashMap<String, JSONObject>()
        actions.optJSONObject("brightness")?.let { result["brightness"] = it }
        if (actions.has("timeoutSec")) result["timeout"] = JSONObject().put("seconds", actions.getInt("timeoutSec"))
        val sound = JSONObject()
        if (actions.has("ringerMode")) sound.put("mode", actions.getString("ringerMode"))
        if (actions.has("ringVolume")) sound.put("ring", actions.getInt("ringVolume"))
        if (actions.has("notificationVolume")) sound.put("notification", actions.getInt("notificationVolume"))
        if (sound.length() > 0) result[SOUND] = sound
        if (actions.has("mediaVolume")) result["media"] = JSONObject().put("percent", actions.getInt("mediaVolume"))
        fun toggle(action: String) {
            if (actions.has(action)) result[action] = JSONObject().put("on", actions.getBoolean(action))
        }

        fun number(action: String, group: String, field: String) {
            if (actions.has(action)) result[group] = JSONObject().put(field, actions.getInt(action))
        }
        toggle("autoRotate")
        toggle("touchSound")
        toggle("haptics")
        toggle("dnd")
        number("alarmVolume", "alarm", "percent")
        number("fontScale", "fontScale", "percent")
        number("blueFilter", "filter", "strength")
        number("extraDim", "dim", "strength")
        return result
    }
}

/** 프리셋 전환 시 저장해 둔 원래 값 중 무엇을 되돌리고 무엇을 버릴지 결정합니다. */
data class RestorePlan(val restore: Set<String>, val discard: Set<String>) {
    companion object {
        fun of(
            baselineKeys: Set<String>,
            previousKeys: Set<String>,
            previousRestores: Boolean,
            nextKeys: Set<String>,
        ): RestorePlan {
            val leaving = baselineKeys - nextKeys
            // 복원을 끈 프리셋이 덮어쓴 값은 그대로 둡니다.
            val discard = if (previousRestores) emptySet() else leaving intersect previousKeys
            return RestorePlan(leaving - discard, discard)
        }
    }
}
