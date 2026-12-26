package com.jacky92q.autopreset.engine

/** 프리셋 적용 결과를 알리는 문구. [failed] 는 [total] 개 설정 중 적용하지 못한 수입니다. */
object ToastMessage {
    fun of(name: String, total: Int, failed: Int): String = when {
        failed == 0 -> "‘$name’ 프리셋을 적용했어요"
        failed < total -> "‘$name’ 적용 · 일부 설정은 제외됐어요"
        else -> "‘$name’ 설정을 적용하지 못했어요"
    }
}
