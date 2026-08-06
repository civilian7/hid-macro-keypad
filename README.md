# HIDKeyboard

미니 매크로 키패드(6키 + 로터리 노브 1개)를 위한 비공식 설정 GUI다. 키보드 조합·멀티미디어 키·마우스 동작을 각 키에 매핑하고, 매핑을 프로파일 파일로 저장·불러오며, 장치 LED 모드를 설정한다. 원본 제조사 프로그램 없이 HID Output Report로 장치와 직접 통신한다.

## 왜 만들었나

제조사가 제공하는 전용 프로그램(`MINI KeyBoard.exe`, ProductName `HIDTester`)에는 두 가지 결정적인 한계가 있다.

- **설정 저장/불러오기가 없다.** 코드 어디에도 Save/Load 경로가 없다. 용도를 바꿀 때마다 6개 키를 손으로 다시 찍어야 한다.
- **장치에서 현재 설정을 읽어올 수 없다.** 읽기 경로 자체가 없다. 지금 키패드에 무엇이 매핑되어 있는지 장치만 봐서는 확인할 방법이 없다.

즉 장치는 쓰기 전용이고, 장치에 이미 구워진 매핑이 "진짜 설정"인지 확인할 도구가 원본 앱에는 없다. 이 앱은 그래서 프로파일을 **파일로** 관리한다 — `%APPDATA%\HIDKeyboard\profiles\*.json` 에 저장된 프로파일 파일이 유일한 진실의 원천(source of truth)이고, 장치는 그 내용을 흘려보내는 대상일 뿐이다. 장치에서 다시 읽어올 수 없으므로, 프로파일 파일을 잃으면 그 설정도 함께 잃는다 — 백업은 사용자 책임이다.

## 대상 장치

| 항목 | 값 |
|---|---|
| VID | `0x1189` |
| PID | `0x8890` |
| 구성 | 물리 키 6개(2행 × 3열) + 로터리 노브 1개(좌회전/누름/우회전) |
| 설정용 인터페이스 | `USB\VID_1189&PID_8890&MI_01` (디바이스 경로에 `mi_01` 포함, vendor-defined HID collection) |

## 빌드 방법

Delphi 13.0(Studio 37.0) Win64 전용. 32비트는 지원하지 않는다.

1. 리소스 컴파일 — 아이콘·매니페스트를 담은 `.res` 를 `brcc32` 로 먼저 만든다 (`HIDKeyboard.rc` → `HIDKeyboard.RES`, `.dpr` 의 `{$R *.res}` 가 이 파일을 그대로 링크한다).

   ```
   "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\brcc32.exe" HIDKeyboard.rc
   ```

2. 컴파일.

   ```
   "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\dcc64.exe" -B -U"C:\works\COMPONENT\core\src" "-NSSystem;Winapi;Vcl;Data" -E"C:\works\Projects\HIDKeyboard\bin" HIDKeyboard.dpr
   ```

   `-U` 는 공용 컴포넌트(`SCLog` 등) 검색 경로, `-E` 는 결과물(`HIDKeyboard.exe`) 출력 폴더다. 빌드 전에 실행 중인 `HIDKeyboard.exe` 를 반드시 종료해야 한다 — 켜져 있으면 링크가 실패한다.

## 프로파일 파일

위치: `%APPDATA%\HIDKeyboard\profiles\<프로파일 이름>.json` (예: `C:\Users\<사용자>\AppData\Roaming\HIDKeyboard\profiles\기본.json`)

앱에서 키를 편집하면 그 즉시 해당 프로파일 파일에 저장된다(별도의 "저장" 버튼 없음). 화면 제목의 `*` 는 파일 미저장이 아니라 **장치에 아직 반영되지 않음**을 뜻한다 — 편집 내용을 실제 키패드에 굽지 않았다면 켜져 있는 표시다.

형식 예시:

```json
{
  "name": "기본",
  "layout": "6key-1knob",
  "layers": {
    "1": {
      "4": {
        "type": "keyboard",
        "steps": [
          { "mods": 10, "code": 22 }
        ]
      },
      "13": {
        "type": "keyboard",
        "steps": [
          { "mods": 0, "code": 6 }
        ]
      }
    }
  }
}
```

- `layers` 의 키는 레이어 번호, 그 안의 키는 물리 키 번호(1~6: 본체 키, 13/14/15: 노브 좌/누름/우)다.
- `type` 은 `keyboard` / `media` / `mouse` 중 하나(LED 는 키 바인딩이 아니라 장치 전역 커맨드라 프로파일에 저장되지 않는다 — 메뉴의 `[LED 설정...]` 으로 그 자리에서 바로 적용한다).
- `steps` 는 순서대로 전송되는 (modifier, keycode) 조합 목록 — `keyboard` 타입만 여러 개(매크로)를 가질 수 있고, `media`/`mouse` 는 항상 하나뿐이다.

## `tools\` 진단 스크립트

앱 없이 프로토콜/HID 계층을 직접 검증할 때 쓰는 PowerShell 스크립트들이다. 모두 `pwsh -ExecutionPolicy Bypass -File <스크립트>` 로 실행한다.

| 스크립트 | 용도 |
|---|---|
| `hidwrite.ps1` | GUI 없이 프로토콜 패킷을 직접 구워 장치에 실측 매핑을 심는다. 레이어 전환, 노브 번호/modifier 비트, 멀티미디어·마우스 인코딩, LED 모드 등을 옵션 스위치(`-Phase2`, `-LayerTest`, `-MediaTest`, `-LedMode` 등)로 개별 검증한다. |
| `keyprobe.ps1` | 물리 키를 누르면 가상 키 코드를 화면에 표시한다. F13~F18 매핑은 화면에 글자를 남기지 않으므로, 어느 물리 키가 어느 코드에 대응하는지 이 도구로 확인한다. |
| `readcaptions.ps1` | 실행 중인 `HIDKeyboard.exe` 창의 모든 자식 컨트롤 텍스트를 열거해 출력한다. GUI를 직접 볼 수 없는 환경(에이전트 등)에서 현재 화면 상태를 확인하는 용도. |
| `readlog.ps1` | 실행 중인 `HIDKeyboard.exe` 의 로그 메모(`memoLog`) 내용을 그대로 읽어온다. 진행 상황과 실제 전송된 패킷을 GUI 없이 확인할 때 쓴다. |

## 알려진 제약

- **레이어를 지원하지 않는다.** 프로토콜/모델 계층은 레이어 개념(최대 3개)을 유지하지만, 실측 결과 이 장치는 매핑 저장소가 한 벌뿐이고 레이어 전환 명령(`0xA1`)을 장치가 무시한다. 앱은 항상 레이어 1만 사용하고 전송한다.
- **장치에서 현재 설정을 읽어올 수 없다.** 위 "왜 만들었나" 절 참조 — 프로파일 파일이 유일한 진실의 원천이다.
- **매크로는 최대 5단계.** 한 키에 연속으로 매핑할 수 있는 키보드 조합은 5개까지다(`MAX_KEY_STEPS`). 멀티미디어·마우스 타입은 애초에 단계가 하나뿐이다.

## 프로토콜 문서

원본 앱을 IL 디스어셈블해 확인한 통신 프로토콜 전체(장치 식별, 전송 형식, 패킷 구조, 레이어/멀티미디어/마우스/LED 인코딩, 실측 근거)는 `docs/superpowers/specs/2026-08-06-hidkeyboard-gui-design.md` 에 기록되어 있다.
