package com.jacky92q.autopreset.service

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import com.jacky92q.autopreset.device.ActionExecutor
import com.jacky92q.autopreset.device.PresetToast
import com.jacky92q.autopreset.device.ScreenFilter
import com.jacky92q.autopreset.device.SettingsApplier
import com.jacky92q.autopreset.engine.ActionGroups
import com.jacky92q.autopreset.engine.Learning
import com.jacky92q.autopreset.engine.PerScreenRotation
import com.jacky92q.autopreset.engine.Preset
import com.jacky92q.autopreset.engine.RestorePlan
import com.jacky92q.autopreset.engine.RuleEngine
import com.jacky92q.autopreset.engine.Snapshot
import com.jacky92q.autopreset.engine.ToastMessage
import org.json.JSONArray
import org.json.JSONObject

/**
 * 프리셋 전환의 단일 진입점(메인 스레드 전용). 적용 상태와 원래 값은 디스크에 저장해
 * 서비스가 재시작돼도 복원할 수 있습니다. 설정은 전환 시점에만 적용하므로
 * 사용자가 직접 바꾼 값을 계속 덮어쓰지 않습니다.
 */
class AutomationController private constructor(
    private val context: Context,
    private val executor: ActionExecutor,
) {
    private val toast = PresetToast(context)
    private val learner = PresetLearner(context, executor)
    private val prefs = context.getSharedPreferences("automation", Context.MODE_PRIVATE)
    private var presets: List<Preset> = parse(prefs.getString("presets", "[]")!!)

    private var pendingSignature: String? = null
    private var pendingSince = 0L
    private var scheduledAt = 0L
    private val failed = LinkedHashMap<String, JSONObject>()

    private var switchedFrom: String? = null
    private var switchedAt = 0L
    private var swapped = false

    var enabled: Boolean
        get() = prefs.getBoolean("enabled", false)
        set(value) {
            prefs.edit().putBoolean("enabled", value).putBoolean("paused", false).apply()
            if (!value) {
                transition(null)
                cancelAlarm()
                ScreenFilter.get(context).clear()
            }
        }

    /** 알림에서 끈 상태. 설정은 되돌리지 않고 그대로 둡니다. */
    val paused: Boolean get() = prefs.getBoolean("paused", false)

    /** 적용 상태와 원래 값은 남겨 두어, 다시 켠 뒤 조건을 벗어나면 정상적으로 복원합니다. */
    fun pause() {
        prefs.edit().putBoolean("enabled", false).putBoolean("paused", true).apply()
        pendingSignature = null
        learner.reset()
        cancelAlarm()
    }

    /** 켜진 프리셋들이 실제로 쓰는 조건. */
    val neededConditions: Set<String>
        get() = presets.filter { it.enabled }.flatMap { it.allConditions }.flatMap { c ->
            listOfNotNull("light".takeIf { c.light != null }, "apps".takeIf { c.apps != null }) + c.states.keys
        }.toSet()

    val activeId: String? get() = prefs.getString("activeId", null)

    val failedKeys: List<String> get() = failed.keys.toList()

    fun presetName(id: String?): String? = presets.firstOrNull { it.id == id }?.name

    /** Dart 가 아직 가져가지 않은 반영 내역은 새 목록 위에도 다시 씁니다. */
    fun sync(json: String) {
        val pending = JSONArray(prefs.getString("learned", "[]")!!)
        val merged = (0 until pending.length()).fold(json) { acc, i -> Learning.patch(acc, pending.getJSONObject(i)) }
        presets = parse(merged)
        prefs.edit().putString("presets", merged).apply()
        scheduledAt = 0
    }

    val hasLearned: Boolean get() = prefs.contains("learned")

    /** Dart 저장소에 반영할 변경 목록(JSON 배열). */
    fun takeLearned(): String {
        val result = prefs.getString("learned", "[]")!!
        prefs.edit().remove("learned").apply()
        return result
    }

    private fun learn(preset: Preset, branch: Int, snapshot: Snapshot) {
        if (!preset.learn) return
        val actions = JSONObject(preset.actionsFor(branch).toString())
        failed.keys.forEach { if (it == "brightness") actions.remove(it) }
        val changes = learner.observe(actions, snapshot) ?: return
        val patch = JSONObject().put("id", preset.id).put("branch", branch).put("actions", changes)
        val json = Learning.patch(prefs.getString("presets", "[]")!!, patch)
        presets = parse(json)
        val pending = JSONArray(prefs.getString("learned", "[]")!!).put(patch)
        val updated = presets.firstOrNull { it.id == preset.id }
        prefs.edit()
            .putString("presets", json)
            .putString("learned", pending.toString())
            // 방금 바뀐 값은 이미 기기에 있으므로 다시 적용하지 않습니다.
            .putString("signature", signatureOf(updated, branch))
            .apply()
        toast.show("‘${preset.name}’ 프리셋에 바꾼 값을 저장했어요", true)
    }

    /** 적용 중인 프리셋을 먼저 해제해, 원래 설정에서 조정을 시작합니다. */
    fun beginCapture(draft: String) {
        transition(null)
        CaptureSession(context, executor).begin(draft)
    }

    /** [immediate] 가 false 면 잠시 동안 같은 결과가 유지될 때만 전환합니다. */
    fun evaluate(snapshot: Snapshot, immediate: Boolean = false) {
        // 직접 맞추는 동안에는 자동 적용을 멈춥니다.
        if (!enabled || CaptureSession(context).active) return
        val switching = followScreen()
        val winner = RuleEngine.select(presets, snapshot, activeId)
        val activeBranch = if (winner?.id == activeId) prefs.getInt("branch", -1) else -1
        val branch = winner?.let { RuleEngine.branchOf(it, snapshot, activeBranch) } ?: -1
        val signature = signatureOf(winner, branch)
        if (signature != prefs.getString("signature", "")) {
            val now = SystemClock.elapsedRealtime()
            if (signature != pendingSignature) {
                pendingSignature = signature
                pendingSince = now
            }
            val debounce = RuleEngine.debounceMillis(presets.firstOrNull { it.id == activeId }, winner)
            if (immediate || now - pendingSince >= debounce) transition(winner, branch)
        } else {
            pendingSignature = null
            // 권한을 나중에 허용한 경우를 위해 실패한 항목만 다시 시도합니다.
            failed.entries.toList().forEach { (key, value) -> if (applyWithBaseline(key, value, winner)) failed.remove(key) }
            // 화면을 바꾼 직후의 변화는 시스템이 한 것이므로 저장하지 않습니다.
            if (switching) learner.reset() else if (winner != null) learn(winner, branch, snapshot)
        }
        scheduleAlarm(snapshot.minuteOfDay)
    }

    /** 폴드를 접거나 편 직후면 true. 그동안 자동 회전을 프리셋 값으로 유지합니다. */
    private fun followScreen(): Boolean {
        val screen = if (context.resources.configuration.smallestScreenWidthDp >= 600) "main" else "cover"
        val last = prefs.getString("screen", null)
        val now = SystemClock.elapsedRealtime()
        if (screen != last) {
            prefs.edit().putString("screen", screen).apply()
            if (last == null) return false
            switchedFrom = last
            switchedAt = now
            swapped = false
        }
        val from = switchedFrom ?: return false
        val saved = JSONObject(prefs.getString("rotationStash", "{}")!!)
        val stash = saved.keys().asSequence().associateWith { saved.getBoolean(it) }
        val active = presets.firstOrNull { it.id == activeId }
        val actions = active?.actionsFor(prefs.getInt("branch", -1))
        val target = actions?.takeIf { it.has("autoRotate") }?.getBoolean("autoRotate")
        if (now - switchedAt > SCREEN_SETTLE_MS) {
            switchedFrom = null
            // 미뤄 둔 복원은 끝났습니다.
            if (target == null && screen in stash) saveStash(stash - screen)
            return false
        }
        val current = executor.capture("autoRotate")?.getBoolean("on") ?: return true
        val baseline = JSONObject(prefs.getString("baseline", "{}")!!)
        val state = PerScreenRotation.State(stash, baseline.optJSONObject("autoRotate")?.getBoolean("on"), swapped)
        val step = PerScreenRotation.step(state, from, screen, target, active?.restore == true, current)
        if (step.state != state) {
            swapped = step.state.swapped
            saveStash(step.state.stash)
            step.state.baseline?.let { saveBaseline(baseline.put("autoRotate", JSONObject().put("on", it))) }
        }
        step.apply?.let { executor.apply("autoRotate", JSONObject().put("on", it)) }
        return true
    }

    private fun saveStash(stash: Map<String, Boolean>) {
        prefs.edit().putString("rotationStash", JSONObject(stash).toString()).apply()
    }

    private fun signatureOf(p: Preset?, branch: Int) = p?.let { "${it.id}|${it.restore}|${it.actionsFor(branch)}" } ?: ""

    private fun transition(next: Preset?, branch: Int = -1) {
        val baseline = JSONObject(prefs.getString("baseline", "{}")!!)
        val previousKeys = JSONArray(prefs.getString("activeKeys", "[]")!!).let { a ->
            (0 until a.length()).map { a.getString(it) }.toSet()
        }
        val nextGroups = next?.let { ActionGroups.from(it.actionsFor(branch)) } ?: LinkedHashMap()
        val plan = RestorePlan.of(
            baseline.keys().asSequence().toSet(),
            previousKeys,
            prefs.getBoolean("activeRestore", true),
            nextGroups.keys,
        )
        baseline.remove("darkMode") // 지원을 중단한 항목
        plan.discard.forEach { baseline.remove(it) }
        plan.restore.filter(baseline::has).forEach { if (executor.apply(it, baseline.getJSONObject(it))) baseline.remove(it) }
        saveBaseline(baseline)

        val previousId = activeId
        learner.reset()
        failed.clear()
        nextGroups.forEach { (key, value) -> if (!applyWithBaseline(key, value, next)) failed[key] = value }

        prefs.edit()
            .putString("activeId", next?.id)
            .putString("signature", signatureOf(next, branch))
            .putInt("branch", branch)
            .putBoolean("activeRestore", next?.restore ?: true)
            .putString("activeKeys", JSONArray(nextGroups.keys.toList()).toString())
            .apply()
        pendingSignature = null

        // 적용 중인 프리셋을 편집한 경우에는 다시 알리지 않습니다.
        if (next != null && next.id != previousId) {
            toast.show(ToastMessage.of(next.name, nextGroups.size, failed.size), failed.isEmpty())
        }
    }

    private fun applyWithBaseline(key: String, value: JSONObject, preset: Preset?): Boolean {
        val baseline = JSONObject(prefs.getString("baseline", "{}")!!)
        val original = if (preset?.restore == true && !baseline.has(key)) executor.capture(key) else null
        if (!executor.apply(key, value)) return false
        if (original != null) saveBaseline(baseline.put(key, original))
        return true
    }

    private fun saveBaseline(baseline: JSONObject) {
        prefs.edit().putString("baseline", baseline.toString()).apply()
    }

    private fun alarmIntent() = PendingIntent.getBroadcast(
        context, 0, Intent(context, TimeAlarmReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** Doze 중에도 시간 조건이 동작하도록 다음 경계에 알람을 겁니다(몇 분 늦을 수 있음). */
    private fun scheduleAlarm(minuteOfDay: Int) {
        val minutes = RuleEngine.minutesToNextBoundary(presets, minuteOfDay) ?: return cancelAlarm()
        val now = System.currentTimeMillis()
        val at = now - now % 60_000 + minutes * 60_000L
        if (at == scheduledAt) return
        scheduledAt = at
        context.getSystemService(AlarmManager::class.java)
            .setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarmIntent())
    }

    private fun cancelAlarm() {
        scheduledAt = 0
        context.getSystemService(AlarmManager::class.java).cancel(alarmIntent())
    }

    companion object {
        private const val SCREEN_SETTLE_MS = 4_000L

        private fun parse(json: String) = runCatching { Preset.listFromJson(json) }.getOrDefault(emptyList())

        @SuppressLint("StaticFieldLeak")
        private var instance: AutomationController? = null

        fun get(context: Context): AutomationController = instance ?: context.applicationContext.let {
            AutomationController(it, SettingsApplier(it)).also { c -> instance = c }
        }
    }
}
