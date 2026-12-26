# AutoPreset

조건(조도·배터리·실행 중인 앱·시간대)을 만족하면 기기 설정을 자동으로 바꾸는 Flutter 앱입니다. 현재 Android 8.0(API 26) 이상을 지원합니다.

## 구조

```
lib/        models · platform(추상화) · state(Riverpod) · ui
android/…/autopreset/
  engine/   조건 판정·복원 계획 (순수 Kotlin, 단위 테스트 대상)
  device/   센서·앱 감시, 설정 적용(ActionExecutor)
  service/  Foreground Service, 부팅·알람 수신기
  PlatformBridge.kt   MethodChannel / EventChannel
```

## 플랫폼 채널

| 채널 | 내용 |
|---|---|
| `autopreset/methods` | `syncPresets`, `setAutomationEnabled`, `getPermissions`, `openPermission`, `getInstalledApps`, `startCapture`, `finishCapture`, `takeCaptureResult` |
| `autopreset/status` | 조도, 배터리, 포그라운드 앱, 적용 중인 프리셋, 실패 항목 |

## 가능한 것과 제한

| 설정 | 필요 권한 | 비고 |
|---|---|---|
| 밝기·자동 밝기·화면 꺼짐·자동 회전 | 시스템 설정 변경 | 제조사에 따라 밝기 비율이 다르게 보일 수 있음 |
| 소리/진동 | 없음 | |
| 무음 | 방해 금지 접근 | 무음 해제에도 필요 |
| 음량 | 없음 | 무음·진동 상태에서는 벨/알림 음량을 건너뜀 |
| Wi‑Fi·모바일 데이터·화질 모드 | 지원 안 함 | Shizuku 등으로 `ActionExecutor` 를 확장해야 함 |

- 프리셋이 적용되면 토스트를 띄웁니다. "다른 앱 위에 표시"를 허용하면 커스텀 디자인, 아니면 시스템 토스트입니다(알림이 꺼져 있으면 시스템 토스트는 안 보일 수 있음). 화면이 꺼져 있으면 띄우지 않습니다.
- 화면이 꺼지면 많은 기기에서 조도 센서가 갱신되지 않고, 앱 조건은 해제됩니다.
- 시간 조건은 절전(Doze) 중 몇 분 늦을 수 있습니다.
- 제조사의 절전 기능이 서비스를 종료할 수 있으니 배터리 최적화에서 제외하세요.

## 실제로 써보면서 맞추기

새 프리셋(+) 또는 기존 프리셋에서 시작하면, 보던 앱으로 돌아가 밝기·음량 등을 조정한 뒤 떠 있는 ✦ 버튼(또는 알림)의 저장을 누릅니다. 저장할 항목을 고른 다음 편집 화면에서 확정합니다. 맞추는 동안 자동화는 멈추고, 끝나면 시작 전 설정으로 돌아갑니다(30분 뒤 자동 취소). 고정 밝기를 저장하려면 자동 밝기를 끄고 조정하세요.

## 조건과 설정

- 조건: 실행 중인 앱, 조도, 배터리/충전, 시간, 폴드 상태(힌지 센서가 있는 기기), 소리 출력, 화면 방향, 네트워크, 미디어 재생, 통화, 절전 모드, 뒤집어 놓기
- 설정: 밝기, 화면 꺼짐, 블루라이트 필터, 추가 어둡게, 소리 모드, 방해 금지, 음량(미디어·벨·알림·알람), 터치음, 터치 진동, 자동 회전, 글자 크기
- 편집 화면에는 기기가 지원하는 항목만 나옵니다.
- 블루라이트 필터·추가 어둡게는 삼성 "편안하게 화면 보기" 가 아니라 앱이 직접 덮는 반투명 층입니다. 스크린샷에도 색이 남고, 알림창·일부 시스템 화면에는 적용되지 않을 수 있습니다.
- 조건 분기: 프리셋 안에서 처음 맞는 분기가 기본 설정을 덮어씁니다. 프리셋은 복사할 수도 있습니다.

## iOS

아직 Android 전용입니다. iOS 는 다른 앱 감지, 시스템 음량·설정 변경, 오버레이, 상시 백그라운드 실행을 허용하지 않아 대부분의 기능을 옮길 수 없습니다. `AutoPresetPlatform.capabilities()` 에서 지원 항목만 돌려주면 UI 가 그에 맞춰집니다.

## 빌드

`main`·`claude/**` push 또는 수동 실행 시 GitHub Actions 가 APK 를 만들어 Artifacts 에 올립니다. `v*` 태그는 Releases 에도 첨부합니다.

로컬: `flutter pub get && flutter analyze && flutter test && flutter build apk --release`

### 서명

키가 없으면 디버그 키로 서명합니다. CI 는 실행마다 디버그 키가 달라질 수 있어, 새 APK 를 덮어 설치할 수 없으면 기존 앱을 지워야 합니다(프리셋도 삭제됨). 계속 사용할 것이라면 저장소 Secrets 에 아래를 등록하세요.

```
keytool -genkeypair -v -keystore release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias autopreset
base64 -w0 release.jks   # → KEYSTORE_BASE64
```

`KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`. 키 파일은 커밋하지 마세요.

## 실기기 확인 목록

- [ ] 권한을 모두 거부한 상태에서 앱이 죽지 않고 안내가 보이는지
- [ ] 센서를 가리면 조도 게이지가 바뀌고 2~3초 뒤 프리셋이 적용되는지
- [ ] 조건 해제 시 이전 값으로 복원되는지 / 복원을 끄면 유지되는지
- [ ] 두 프리셋이 겹칠 때 위에 있는 것이 적용되는지
- [ ] 앱을 최근 목록에서 지워도, 재부팅해도 동작하는지
- [ ] 화면을 끈 채 시간 조건 경계를 지나면 적용되는지
