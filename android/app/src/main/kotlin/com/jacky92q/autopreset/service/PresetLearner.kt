package com.jacky92q.autopreset.service

import android.app.KeyguardManager
import android.content.Context
import android.os.PowerManager
import android.os.SystemClock
import com.jacky92q.autopreset.device.ActionExecutor
import com.jacky92q.autopreset.device.ActionValues
import com.jacky92q.autopreset.engine.Learning
import com.jacky92q.autopreset.engine.Snapshot
import org.json.JSONObject

/**
 * 프리셋이 적용된 동안 설정이 바뀌는지 지켜봅니다(메인 스레드 전용).
 * 적용 직후와 출력 장치·화면 구성이 바뀐 직후의 변화는 사용자의 것이 아니므로 기준만 다시 잡습니다.
 */
class PresetLearner(private val context: Context, executor: ActionExecutor) {
    private val values = ActionValues(context, executor)
    private val power = context.getSystemService(PowerManager::class.java)
    private val keyguard = context.getSystemService(KeyguardManager::class.java)

    private var environment = ""
    private var since = 0L
    private var reference: JSONObject? = null
    private var candidate = ""
    private var candidateSince = 0L

    fun reset() {
        environment = ""
        reference = null
        candidate = ""
    }

    /** 잠시 유지된 사용자 변경이 있으면 돌려줍니다. */
    fun observe(actions: JSONObject, snapshot: Snapshot): JSONObject? {
        if (!power.isInteractive || keyguard.isKeyguardLocked) {
            reset()
            return null
        }
        val now = SystemClock.elapsedRealtime()
        val current = "${snapshot.states["audio"]}|${snapshot.states["powerSave"]}|" +
            "${context.resources.configuration.smallestScreenWidthDp}"
        if (current != environment) {
            reset()
            environment = current
            since = now
        }
        if (now - since < SETTLE_MS) return null
        val read = values.read()
        val base = reference ?: run {
            reference = read
            return null
        }
        val changes = Learning.changes(actions, base, read)
        if (changes.length() == 0) {
            candidate = ""
            return null
        }
        // 슬라이더를 움직이는 중에는 저장하지 않습니다.
        if (changes.toString() != candidate) {
            candidate = changes.toString()
            candidateSince = now
            return null
        }
        if (now - candidateSince < STABLE_MS) return null
        reference = read
        candidate = ""
        return changes
    }

    private companion object {
        const val SETTLE_MS = 2_500L
        const val STABLE_MS = 3_000L
    }
}
