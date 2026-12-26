package com.jacky92q.autopreset

import com.jacky92q.autopreset.engine.CaptureDiff
import com.jacky92q.autopreset.engine.LightCondition
import com.jacky92q.autopreset.engine.Preset
import com.jacky92q.autopreset.engine.RestorePlan
import com.jacky92q.autopreset.engine.RuleEngine
import com.jacky92q.autopreset.engine.Snapshot
import com.jacky92q.autopreset.engine.TimeCondition
import com.jacky92q.autopreset.engine.ToastMessage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RuleEngineTest {
    private fun preset(id: String, priority: Int = 0, light: LightCondition? = null, time: TimeCondition? = null) =
        Preset(id, id, enabled = true, priority = priority, restore = true, light = light, time = time)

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
