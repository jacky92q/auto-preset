# Play 스토어 등록 안내

## 1. 계정과 파일

1. https://play.google.com/console 에서 개발자 계정 만들기 (등록비 25달러, 본인 인증 필요)
2. 앱 만들기: 이름 `AutoPreset`, 기본 언어 한국어, 앱, 무료
3. 업로드 파일: GitHub Actions 빌드의 `AutoPreset-aab`

### 앱 서명 (첫 업로드 때 결정, 나중에 바꿀 수 없음)

- **Google이 만든 키(기본값)**: 직접 설치한 APK 위에 스토어 버전이 업데이트되지 않아, 지우고 다시 설치해야 합니다.
- **기존 키 업로드**: `autopreset-release.jks` 를 Console 안내(PEPK 도구)대로 올리면 이어서 업데이트됩니다.

## 2. 스토어 등록정보

**간단한 설명**

> 조도·시간·앱·배터리에 맞춰 밝기와 음량을 자동으로 바꿔 줍니다.

**자세한 설명**

> AutoPreset은 상황에 맞는 설정을 한 번 만들어 두면 알아서 바꿔 주는 앱입니다.
>
> ■ 조건: 조도, 시간과 요일, 배터리, 사용 중인 앱, 이어폰·블루투스, 화면 방향, 네트워크, 폴드 상태 등
> ■ 설정: 밝기, 화면 자동 꺼짐, 음량, 소리 모드, 방해 금지, 블루라이트 필터, 자동 회전, 글자 크기 등
>
> · 실제 상황에서 직접 맞춰 보고 그대로 프리셋으로 저장
> · 조건에서 벗어나면 원래 설정으로 복원
> · 계정, 광고, 인터넷 연결 없이 기기 안에서만 동작
>
> 지원하는 조건과 설정은 기기에 따라 다릅니다. 일부 기능은 권한 허용이 필요합니다.

**이미지**: `docs/store/icon-512.png`, `docs/store/feature-1024x500.png`, 휴대전화 스크린샷 2장 이상(직접 촬영)

**카테고리**: 도구

## 3. 앱 콘텐츠

- 개인정보처리방침 URL: https://github.com/jacky92q/auto-preset/blob/main/docs/privacy.md (main 병합 후 열림)
- 광고: 없음 / 앱 액세스 권한: 제한 없음 / 타겟층: 18세 이상
- 데이터 보안: 수집하거나 공유하는 데이터 없음

### 포그라운드 서비스 신고 (specialUse)

- 기능 설명: `The app applies user-defined device settings (brightness, volume, etc.) when conditions such as ambient light, foreground app, battery or time are met. The service monitors these conditions while the user has automation turned on.`
- 중단 시 영향: `Presets would not be applied or restored at the moment the condition changes, so the core feature stops working.`
- 영상(직접 녹화, 링크 제출): 자동화 켜기 → 상태 알림 확인 → 조건 충족 → 설정 변경 → 알림에서 끄기

## 4. 심사에서 걸릴 수 있는 것

- `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`: 핵심 기능에 지장이 있을 때만 허용됩니다. 작업 자동화 앱은 Android 문서의 허용 사례입니다. 거절되면 배터리 설정 목록 화면을 여는 방식으로 바꿉니다.
- `specialUse` 서비스: 심사 대상입니다.
- `SYSTEM_ALERT_WINDOW`, `PACKAGE_USAGE_STATS`: 설명과 영상에 용도를 분명히 보여 주세요.

## 5. 출시 순서

2023년 11월 13일 이후 만든 개인 계정은 비공개 테스트에 **테스터 12명 이상이 14일 연속** 참여해야 프로덕션 출시를 신청할 수 있습니다.

내부 테스트(본인 확인) → 비공개 테스트(12명, 14일) → 프로덕션 신청 → 심사
