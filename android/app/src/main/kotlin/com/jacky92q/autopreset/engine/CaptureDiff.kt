package com.jacky92q.autopreset.engine

/** 조정 시작 시점과 저장 시점의 액션 값을 비교해 바뀐 항목을 찾습니다. */
object CaptureDiff {
    fun changed(start: Map<String, String>, end: Map<String, String>): List<String> =
        end.filter { (key, value) -> start[key] != value }.keys.toList()
}
