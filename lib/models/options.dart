/// 값이 몇 가지로 정해진 조건. JSON 은 {"values": [...]} 형태입니다.
const stateConditions = <String, (String, Map<String, String>)>{
  'fold': ('폴드 상태', {'folded': '접음', 'half': '반쯤 접음', 'open': '펼침'}),
  'audio': (
    '소리 출력',
    {'speaker': '스피커', 'wired': '유선 이어폰', 'bluetooth': '블루투스'},
  ),
  'orientation': ('화면 방향', {'portrait': '세로', 'landscape': '가로'}),
  'network': (
    '네트워크',
    {'wifi': 'Wi-Fi', 'cellular': '모바일 데이터', 'none': '연결 없음'},
  ),
  'mediaPlaying': ('미디어 재생', {'on': '재생 중', 'off': '재생 안 함'}),
  'call': ('통화', {'on': '통화 중', 'off': '통화 아님'}),
  'powerSave': ('절전 모드', {'on': '절전 켜짐', 'off': '절전 꺼짐'}),
  'faceDown': ('뒤집어 놓기', {'on': '화면이 바닥을 향함', 'off': '바로 놓음'}),
};

const toggleActions = {'autoRotate', 'touchSound', 'haptics', 'dnd'};

/// 직접 그리는 화면 필터. "다른 앱 위에 표시" 권한이 필요합니다.
const overlayActions = {'blueFilter', 'extraDim'};
