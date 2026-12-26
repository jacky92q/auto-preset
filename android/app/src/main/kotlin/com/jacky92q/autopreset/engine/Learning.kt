package com.jacky92q.autopreset.engine

import org.json.JSONArray
import org.json.JSONObject

/** 적용 중에 사용자가 바꾼 값을 프리셋에 반영하는 순수 로직. 값은 액션 형식(JSON)입니다. */
object Learning {
    /**
     * 프리셋이 다루는 항목([actions]) 중 [reference] 이후 달라진 것만 돌려줍니다.
     * 프리셋에 없는 항목은 추가하지 않습니다.
     */
    fun changes(actions: JSONObject, reference: JSONObject, current: JSONObject): JSONObject {
        val result = JSONObject()
        actions.keys().forEach { key ->
            if (!reference.has(key) || !current.has(key)) return@forEach
            val before = reference.get(key)
            val after = current.get(key)
            val changed = if (key == "brightness") {
                brightnessChanged(before as JSONObject, after as JSONObject)
            } else {
                before.toString() != after.toString()
            }
            if (changed) result.put(key, after)
        }
        return result
    }

    /** 자동 밝기에서는 밝기 값이 저절로 변하므로 켜짐 여부만 봅니다. */
    private fun brightnessChanged(before: JSONObject, after: JSONObject): Boolean {
        val auto = after.getBoolean("auto")
        if (before.getBoolean("auto") != auto) return true
        return !auto && before.getInt("level") != after.getInt("level")
    }

    /** [patch] = {id, branch, actions}. 분기가 덮어쓰던 항목은 분기에, 나머지는 기본 설정에 씁니다. */
    fun patch(presetsJson: String, patch: JSONObject): String {
        val presets = JSONArray(presetsJson)
        for (i in 0 until presets.length()) {
            val preset = presets.getJSONObject(i)
            if (preset.getString("id") != patch.getString("id")) continue
            val branch = preset.optJSONArray("branches")?.optJSONObject(patch.getInt("branch"))?.optJSONObject("actions")
            val base = preset.getJSONObject("actions")
            val actions = patch.getJSONObject("actions")
            actions.keys().forEach { key ->
                val target = if (branch?.has(key) == true) branch else base
                target.put(key, actions.get(key))
            }
        }
        return presets.toString()
    }
}
