package com.jacky92q.autopreset.engine

/**
 * 폴더블은 자동 회전 값을 화면(커버/메인)마다 따로 기억해, 접거나 펼 때 시스템이 값을 바꿉니다.
 * 화면이 바뀌었을 때 프리셋 값을 다시 적용하고 화면별 원래 값을 관리하는 순수 로직.
 */
object PerScreenRotation {
    /**
     * [stash] 는 지금 보고 있지 않은 화면의 원래 값, [baseline] 은 복원에 쓸 값,
     * [swapped] 는 이번 전환에서 baseline 을 이미 새 화면 것으로 바꿨는지입니다.
     */
    data class State(val stash: Map<String, Boolean>, val baseline: Boolean?, val swapped: Boolean)

    /** [apply] 가 null 이 아니면 그 값을 기기에 씁니다. */
    data class Step(val state: State, val apply: Boolean?)

    /** [target] 은 적용 중인 프리셋의 자동 회전 값(없으면 null), [current] 는 기기의 지금 값. */
    fun step(state: State, from: String, to: String, target: Boolean?, restores: Boolean, current: Boolean): Step {
        // 프리셋을 벗어난 뒤 처음 온 화면이면 미뤄 둔 원래 값을 돌려줍니다.
        if (target == null) return Step(state, state.stash[to]?.takeIf { it != current })

        var next = state
        // 값이 같고 기록도 없으면 화면별 저장이 없는 기기일 수 있어 baseline 을 그대로 둡니다.
        if (!state.swapped && restores && (to in state.stash || current != target)) {
            val stash = state.stash.toMutableMap()
            state.baseline?.let { stash[from] = it }
            val baseline = stash.remove(to) ?: current
            next = State(stash, baseline, true)
        }
        return Step(next, target.takeIf { it != current })
    }
}
