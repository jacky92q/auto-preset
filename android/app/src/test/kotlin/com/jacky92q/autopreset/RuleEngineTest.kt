package com.jacky92q.autopreset

import com.jacky92q.autopreset.engine.CaptureDiff
import com.jacky92q.autopreset.engine.Conditions
import com.jacky92q.autopreset.engine.Learning
import com.jacky92q.autopreset.engine.PerScreenRotation
import com.jacky92q.autopreset.engine.LightCondition
import com.jacky92q.autopreset.engine.Preset
import com.jacky92q.autopreset.engine.RestorePlan
import com.jacky92q.autopreset.engine.RuleEngine
import com.jacky92q.autopreset.engine.Snapshot
import com.jacky92q.autopreset.engine.TimeCondition
import com.jacky92q.autopreset.engine.ToastMessage
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RuleEngineTest {
    private fun preset(id: String, priority: Int = 0, light: LightCondition? = null, time: TimeCondition? = null) =
        Preset(id, id, enabled = true, priority = priority, restore = true, conditions = Conditions(light = light, time = time))

    @Test
    fun highestPriorityWins() {
        val dark = LightCondition(null, 50.0)
        val presets = listOf(preset("low", 1, dark), preset("high", 2, dark))
        assertEquals("high", RuleEngine.select(presets, Snapshot(lux = 10f), null)?.id)
    }

    @Test
    fun presetWithoutConditionsNeverMatches() {
        assertNull(RuleEngine.select(listOf(preset("empty")), Snapshot(), null))
    }

    @Test
    fun lightHysteresisKeepsActivePreset() {
        val p = preset("dark", light = LightCondition(null, 50.0))
        assertFalse(RuleEngine.matches(p, Snapshot(lux = 53f)))
        assertTrue(RuleEngine.matches(p, Snapshot(lux = 53f), active = true))
    }

    @Test
    fun overnightRangeUsesStartDay() {
        // 월요일 23:00 ~ 07:00
        val p = preset("night", time = TimeCondition(23 * 60, 7 * 60, setOf(1)))
        assertTrue(RuleEngine.matches(p, Snapshot(minuteOfDay = 23 * 60 + 30, dayOfWeek = 1)))
        assertTrue(RuleEngine.matches(p, Snapshot(minuteOfDay = 6 * 60, dayOfWeek = 2)))
        assertFalse(RuleEngine.matches(p, Snapshot(minuteOfDay = 6 * 60, dayOfWeek = 1)))
        assertFalse(RuleEngine.matches(p, Snapshot(minuteOfDay = 7 * 60, dayOfWeek = 2)))
    }

    @Test
    fun parsesDartJson() {
        val json = """[{"id":"a","name":"n","enabled":true,"priority":1,"restore":false,
            "conditions":{"battery":{"max":20,"charging":false}},"actions":{"timeoutSec":30}}]"""
        val p = Preset.listFromJson(json).single()
        assertTrue(RuleEngine.matches(p, Snapshot(battery = 20)))
        assertFalse(RuleEngine.matches(p, Snapshot(battery = 20, charging = true)))
    }

    @Test
    fun captureDiffListsChangedKeysOnly() {
        val start = mapOf("mediaVolume" to "50", "autoRotate" to "true")
        val end = mapOf("mediaVolume" to "80", "autoRotate" to "true", "ringerMode" to "vibrate")
        assertEquals(listOf("mediaVolume", "ringerMode"), CaptureDiff.changed(start, end))
    }

    @Test
    fun onlyLightPresetsWaitLonger() {
        val dark = preset("dark", light = LightCondition(null, 50.0))
        val night = preset("night", time = TimeCondition(0, 60, emptySet()))
        assertEquals(700L, RuleEngine.debounceMillis(null, night))
        assertEquals(2_000L, RuleEngine.debounceMillis(dark, null))
    }

    @Test
    fun firstMatchingBranchOverridesBaseActions() {
        val json = """[{"id":"a","conditions":{"apps":{"packages":["yt"]}},
            "actions":{"timeoutSec":60,"mediaVolume":50},
            "branches":[{"conditions":{"light":{"max":30}},"actions":{"mediaVolume":20}},
                        {"conditions":{"fold":{"values":["open"]}},"actions":{"mediaVolume":80}}]}]"""
        val p = Preset.listFromJson(json).single()
        val dark = Snapshot(lux = 10f, foregroundApp = "yt", states = mapOf("fold" to "open"))
        assertEquals(0, RuleEngine.branchOf(p, dark, -1))
        assertEquals(1, RuleEngine.branchOf(p, dark.copy(lux = 500f), -1))
        assertEquals(-1, RuleEngine.branchOf(p, Snapshot(lux = 500f), -1))
        assertEquals(20, p.actionsFor(0).getInt("mediaVolume"))
        assertEquals(60, p.actionsFor(0).getInt("timeoutSec"))
        assertEquals(50, p.actionsFor(-1).getInt("mediaVolume"))
    }

    @Test
    fun unknownConditionNeverMatches() {
        val p = Preset.listFromJson("""[{"id":"a","conditions":{"future":{}}}]""").single()
        assertFalse(RuleEngine.matches(p, Snapshot()))
    }

    @Test
    fun learnsOnlyChangedValuesThePresetControls() {
        val actions = JSONObject("""{"mediaVolume":40,"brightness":{"auto":true,"level":10}}""")
        val before = JSONObject("""{"mediaVolume":40,"timeoutSec":30,"brightness":{"auto":true,"level":10}}""")
        val after = JSONObject("""{"mediaVolume":60,"timeoutSec":60,"brightness":{"auto":true,"level":55}}""")
        val changes = Learning.changes(actions, before, after)
        assertEquals(listOf("mediaVolume"), changes.keys().asSequence().toList())
    }

    @Test
    fun patchWritesToTheBranchThatOverridesTheValue() {
        val json = """[{"id":"a","actions":{"mediaVolume":40,"timeoutSec":30},
            "branches":[{"conditions":{},"actions":{"mediaVolume":20}}]}]"""
        val patch = JSONObject("""{"id":"a","branch":0,"actions":{"mediaVolume":70,"timeoutSec":60}}""")
        val p = Preset.listFromJson(Learning.patch(json, patch)).single()
        assertEquals(40, p.actions.getInt("mediaVolume"))
        assertEquals(60, p.actions.getInt("timeoutSec"))
        assertEquals(70, p.actionsFor(0).getInt("mediaVolume"))
        assertTrue(p.learn)
    }

    @Test
    fun unfoldingKeepsPresetRotationAndRemembersEachScreen() {
        // 커버(원래 켜짐)에서 끔 프리셋 적용 중, 펼치니 메인 화면 값(켜짐)으로 바뀜.
        val folded = PerScreenRotation.State(emptyMap(), baseline = true, swapped = false)
        val unfold = PerScreenRotation.step(folded, "cover", "main", target = false, restores = true, current = true)
        assertEquals(false, unfold.apply)
        assertEquals(mapOf("cover" to true), unfold.state.stash)
        assertEquals(true, unfold.state.baseline)

        // 프리셋을 벗어난 뒤 접으면 커버에 남은 값을 원래대로.
        val left = PerScreenRotation.State(mapOf("cover" to true), baseline = null, swapped = false)
        val fold = PerScreenRotation.step(left, "main", "cover", target = null, restores = false, current = false)
        assertEquals(true, fold.apply)

        // 화면별 저장이 없는 기기: 값이 그대로면 아무것도 하지 않습니다.
        val shared = PerScreenRotation.step(folded, "cover", "main", target = false, restores = true, current = false)
        assertEquals(null, shared.apply)
        assertEquals(folded, shared.state)
    }

    @Test
    fun toastMessageReflectsFailures() {
        assertEquals("‘A’ 프리셋을 적용했어요", ToastMessage.of("A", 2, 0))
        assertEquals("‘A’ 적용 · 일부 설정은 제외됐어요", ToastMessage.of("A", 2, 1))
        assertEquals("‘A’ 설정을 적용하지 못했어요", ToastMessage.of("A", 2, 2))
    }

    @Test
    fun restorePlanKeepsValuesOfNonRestoringPreset() {
        val plan = RestorePlan.of(setOf("brightness", "media"), setOf("brightness"), false, emptySet())
        assertEquals(setOf("brightness"), plan.discard)
        assertEquals(setOf("media"), plan.restore)
    }
}
