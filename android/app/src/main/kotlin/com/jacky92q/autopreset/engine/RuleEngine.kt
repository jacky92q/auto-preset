package com.jacky92q.autopreset.engine

import kotlin.math.max

/** Android 에 의존하지 않는 순수 판정 로직. */
object RuleEngine {
    /** 조건을 모두 만족하는 프리셋 중 우선순위가 가장 높은 것. */
    fun select(presets: List<Preset>, s: Snapshot, activeId: String?): Preset? =
        presets
            .filter { it.enabled && matches(it, s, it.id == activeId) }
            .sortedWith(compareByDescending<Preset> { it.priority }.thenBy { it.id })
            .firstOrNull()

    fun matches(p: Preset, s: Snapshot, active: Boolean = false): Boolean = matches(p.conditions, s, active)

    fun matches(c: Conditions, s: Snapshot, active: Boolean = false): Boolean {
        // 조건이 하나도 없으면 항상 적용되는 사고를 막기 위해 제외합니다.
        if (c.isEmpty) return false
        return (c.light?.let { light(it, s, active) } ?: true) &&
            (c.battery?.let { battery(it, s) } ?: true) &&
            (c.apps?.let { s.foregroundApp != null && s.foregroundApp in it } ?: true) &&
            (c.time?.let { time(it, s) } ?: true) &&
            c.states.all { (key, allowed) -> s.states[key] in allowed }
    }

    /** 처음으로 만족하는 분기의 번호. 없으면 -1. */
    fun branchOf(p: Preset, s: Snapshot, activeBranch: Int): Int =
        p.branches.indices.firstOrNull { matches(p.branches[it].conditions, s, it == activeBranch) } ?: -1

    /** 이미 적용 중이면 경계를 10%(최소 5 lux) 넓혀 깜빡임을 막습니다(히스테리시스). */
    private fun light(c: LightCondition, s: Snapshot, active: Boolean): Boolean {
        val lux = s.lux?.toDouble() ?: return false
        fun margin(v: Double) = if (active) max(5.0, v * 0.1) else 0.0
        if (c.min != null && lux < c.min - margin(c.min)) return false
        if (c.max != null && lux > c.max + margin(c.max)) return false
        return true
    }

    private fun battery(c: BatteryCondition, s: Snapshot): Boolean {
        val level = s.battery ?: return false
        if (c.min != null && level < c.min) return false
        if (c.max != null && level > c.max) return false
        return c.charging == null || c.charging == s.charging
    }

    /** 자정을 넘는 구간은 "시작한 날"의 요일로 판단합니다. start == end 는 하루 종일. */
    private fun time(c: TimeCondition, s: Snapshot): Boolean {
        fun on(day: Int) = c.days.isEmpty() || day in c.days
        val now = s.minuteOfDay
        return when {
            c.start == c.end -> on(s.dayOfWeek)
            c.start < c.end -> now >= c.start && now < c.end && on(s.dayOfWeek)
            now >= c.start -> on(s.dayOfWeek)
            now < c.end -> on(if (s.dayOfWeek == 1) 7 else s.dayOfWeek - 1)
            else -> false
        }
    }

    /**
     * 전환 전에 결과가 유지돼야 하는 시간. 센서처럼 흔들리는 값은 길게,
     * 앱 전환처럼 분명한 변화는 잠깐 스쳐 가는 화면만 거를 만큼 짧게 둡니다.
     */
    fun debounceMillis(current: Preset?, next: Preset?): Long {
        val noisy = listOfNotNull(current, next).flatMap { it.allConditions }.any { c ->
            c.light != null || c.states.keys.any { it in NOISY_STATES }
        }
        return if (noisy) 2_000L else 700L
    }

    private val NOISY_STATES = setOf("fold", "faceDown", "mediaPlaying", "orientation")

    /** 다음 시간 조건 경계까지 남은 분(1..1440). 시간 조건이 없으면 null. */
    fun minutesToNextBoundary(presets: List<Preset>, now: Int): Int? =
        presets
            .filter { it.enabled }
            .flatMap { it.allConditions }
            .mapNotNull { it.time }
            .flatMap { listOf(it.start, it.end) }
            .map { val d = (it - now + 1440) % 1440; if (d == 0) 1440 else d }
            .minOrNull()
}
