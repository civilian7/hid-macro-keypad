# HIDKeyboard 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 미니 매크로 키패드(VID 0x1189 / PID 0x8890)의 키 6개와 노브 1개에 키보드·멀티미디어·마우스 동작을 매핑하고 프로파일로 관리하는 Delphi VCL 앱을 만든다.

**Architecture:** HID 통신(`MiniKB.HID`) / 패킷 조립(`MiniKB.Protocol`) / 데이터 모델(`MiniKB.Model`) / UI 를 계층 분리한다. `MiniKB.Protocol` 은 장치를 모르는 순수 함수 집합이라 장치 없이 드라이런 로그로 검증할 수 있다. 프로토콜 해석이 틀렸을 때 고칠 곳이 한 곳으로 모인다.

**Tech Stack:** Delphi 13 (Studio 37.0), VCL, Win64, Win32 HID API (`setupapi.dll` + `hid.dll`) 직접 호출, `System.JSON`, `SCLog`

**설계 스펙:** `docs/superpowers/specs/2026-08-06-hidkeyboard-gui-design.md`

## Global Constraints

- **타깃:** Win64 전용. 32비트 빌드 구성을 만들지 않는다
- **컴파일러:** `"C:/Program Files (x86)/Embarcadero/Studio/37.0/bin/dcc64.exe"` — 다른 버전 사용 금지
- **테스트 코드를 작성하지 않는다.** 전역 CLAUDE.md 규칙(명시적 요청 시에만 작성)에 따른다. DUnitX 픽스처, `*Smoke.dpr` 모두 만들지 않는다. 각 태스크의 검증은 **컴파일 통과 + 드라이런 로그 육안 확인 + 실장치 동작 확인**으로 한다
- **파일 인코딩:** `.pas` / `.dfm` / `.dpr` 는 UTF-8 BOM + CRLF. PostToolUse hook 이 자동 보정하므로 수동 처리 불필요
- **폼 유닛은 `.pas` + `.dfm` 쌍이 반드시 함께 존재**해야 한다. `implementation` 바로 아래에 `{$R *.dfm}`
- **DPI:** 매니페스트에 PerMonitorV2 선언, 폼 `Scaled := True`. 렌더 수치는 96DPI 논리값으로 두고 사용 시점에 `MulDiv(AValue, FCurrentPPI, 96)` 로 스케일
- **로깅:** `SCLog` 유닛(`C:\works\COMPONENT\core\src\SCLog.pas`)의 `TSCLog.Instance` 사용. 태그는 `'HID'` / `'PROTO'` / `'PROFILE'` / `'UI'`. `ShowMessage`/`WriteLn` 으로 로그를 남기지 않는다
- **장치 상수:** VID `$1189`, PID `$8890`, 인터페이스 경로에 `mi_01` 포함
- **코딩 컨벤션:** 전역 CLAUDE.md 의 Delphi Coding Standards 전부 적용. 특히 —
  - 지역변수 `L` / 파라미터 `A` / 필드 `F` 접두어, 인라인 선언 우선, **1행 1변수**
  - 들여쓰기 공백 2칸, Allman 스타일 `begin`/`end`
  - `else if` 금지 (`else` 다음 줄에 `if`)
  - `Exit` / `Break` / `Continue` / `raise` 는 단독 행
  - `uses` 절은 `{$REGION 'uses'}` 로 감싸고 한 줄에 하나씩, 정규 네임스페이스 접두어 필수
  - 열거형은 멀티라인, 집합형은 열거형 선언 후 `set of`
  - `public` 멤버에 XML 문서 주석 (`summary` / `param` / `returns` / `exception`)
  - `with` / `goto` / 빈 `except` 금지
  - 클래스 선언부에서 `function` 뒤 공백 2칸으로 `procedure` 와 이름 시작 열을 맞춤

---

## 파일 구조

| 파일 | 책임 |
|---|---|
| `HIDKeyboard.dpr` | 진입점. 메인 폼 생성 |
| `HIDKeyboard.manifest` | PerMonitorV2 DPI 선언 |
| `src\MiniKB.Types.pas` | 공용 타입·상수·예외 계층. 다른 모든 유닛이 참조 |
| `src\MiniKB.HID.pas` | Win32 HID 래핑 — 열거·열기·쓰기·ReportID 탐지·핫플러그 |
| `src\MiniKB.KeyCodes.pas` | HID usage code ↔ 표시 이름 테이블 (키보드/멀티미디어/마우스) |
| `src\MiniKB.Model.pas` | `TKeyStep` · `TKeyBinding` · `TProfile` |
| `src\MiniKB.Protocol.pas` | `TProfile` → `TArray<TKBPacket>` 조립. 순수 함수 |
| `src\MiniKB.Layout.pas` | 물리 배치 정의. 키 번호 ↔ 화면 위치·표시 이름 |
| `src\MiniKB.Profile.pas` | 프로파일 JSON 직렬화 + 파일 IO |
| `src\MiniKB.Capture.pas` | 로우레벨 훅 기반 키 조합 캡처 |
| `src\Main.pas` / `.dfm` | 메인 폼 |
| `src\LEDConfig.pas` / `.dfm` | LED 설정 다이얼로그 |

의존 방향은 한 방향이다. `MiniKB.Types` ← 나머지 전부, `MiniKB.Protocol` ← `Model` + `KeyCodes` + `Types`, UI ← 전부. **`MiniKB.Protocol` 은 `MiniKB.HID` 를 참조하지 않는다.**

---

### Task 1: 프로젝트 골격과 HID 연결 계층

장치를 찾아 열고 ReportID를 탐지해 화면에 표시하는 것까지. 이 태스크가 끝나면 **스펙 8.2(ReportID 실측값)가 확정된다.**

**Files:**
- Create: `HIDKeyboard.dpr`
- Create: `HIDKeyboard.manifest`
- Create: `src\MiniKB.Types.pas`
- Create: `src\MiniKB.HID.pas`
- Create: `src\Main.pas`, `src\Main.dfm`

**Interfaces:**
- Produces:
  - `TKBPacket = record ReportID: Byte; Data: array[0..7] of Byte; end`
  - `EHIDKeyboardError`, `EHIDDeviceNotFound`, `EHIDWriteError`, `EProfileLoadError`
  - `TMiniKBDevice.Connect: Boolean`, `.Disconnect`, `.IsConnected: Boolean`, `.ReportID: Byte`, `.WritePacket(const APacket: TKBPacket): Boolean`
  - 상수 `MINIKB_VID = $1189`, `MINIKB_PID = $8890`

- [ ] **Step 1: 디렉터리와 매니페스트 생성**

`C:\works\Projects\HIDKeyboard\src\` 를 만든다.

`HIDKeyboard.manifest`:

```xml
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0">
  <assemblyIdentity type="win32" name="HIDKeyboard" version="1.0.0.0"/>
  <application xmlns="urn:schemas-microsoft-com:asm.v3">
    <windowsSettings>
      <dpiAware xmlns="http://schemas.microsoft.com/SMI/2005/WindowsSettings">true/pm</dpiAware>
      <dpiAwareness xmlns="http://schemas.microsoft.com/SMI/2016/WindowsSettings">PerMonitorV2</dpiAwareness>
    </windowsSettings>
  </application>
  <dependency>
    <dependentAssembly>
      <assemblyIdentity type="win32" name="Microsoft.Windows.Common-Controls"
        version="6.0.0.0" processorArchitecture="*" publicKeyToken="6595b64144ccf1df" language="*"/>
    </dependentAssembly>
  </dependency>
</assembly>
```

- [ ] **Step 2: `MiniKB.Types.pas` 작성**

```pascal
unit MiniKB.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  /// <summary>키패드 벤더 ID.</summary>
  MINIKB_VID = $1189;
  /// <summary>키패드 프로덕트 ID.</summary>
  MINIKB_PID = $8890;
  /// <summary>설정용 인터페이스를 식별하는 디바이스 경로 조각.</summary>
  MINIKB_INTERFACE = 'mi_01';
  /// <summary>한 패킷의 유효 데이터 길이(바이트).</summary>
  MINIKB_PACKET_SIZE = 8;
  /// <summary>장치 쓰기 타임아웃(밀리초).</summary>
  MINIKB_WRITE_TIMEOUT = 500;

  /// <summary>키 하나에 담을 수 있는 최대 매크로 단계 수.</summary>
  MAX_KEY_STEPS = 6;
  /// <summary>지원 레이어 수.</summary>
  MAX_LAYERS = 3;

type
  /// <summary>키에 할당할 동작의 종류. 값은 프로토콜의 키타입 코드와 일치한다.</summary>
  TKeyActionType = (
    katKeyboard,
    katMedia,
    katMouse,
    katLED
  );

  TKeyActionTypeHelper = record helper for TKeyActionType
    /// <summary>프로토콜 패킷에 실리는 키타입 코드를 반환한다.</summary>
    function ToProtocolCode: Byte;
    /// <summary>UI 표시용 한글 이름을 반환한다.</summary>
    function ToString: string;
  end;

  /// <summary>장치로 전송하는 단일 리포트.</summary>
  TKBPacket = record
    ReportID: Byte;
    Data: array[0..MINIKB_PACKET_SIZE - 1] of Byte;
    /// <summary>패킷 내용을 'RR | DD DD ...' 형식의 16진 문자열로 반환한다.</summary>
    function ToHexString: string;
  end;

  EHIDKeyboardError = class(Exception);
  EHIDDeviceNotFound = class(EHIDKeyboardError);
  EHIDWriteError = class(EHIDKeyboardError);
  EProfileLoadError = class(EHIDKeyboardError);

implementation

{$REGION 'TKeyActionTypeHelper'}
function TKeyActionTypeHelper.ToProtocolCode: Byte;
begin
  case Self of
    katKeyboard:
      Result := 1;
    katMedia:
      Result := 2;
    katMouse:
      Result := 3;
    katLED:
      Result := 8;
  else
    Result := 1;
  end;
end;

function TKeyActionTypeHelper.ToString: string;
begin
  case Self of
    katKeyboard:
      Result := '키보드';
    katMedia:
      Result := '멀티미디어';
    katMouse:
      Result := '마우스';
    katLED:
      Result := 'LED';
  else
    Result := '알 수 없음';
  end;
end;
{$ENDREGION}

{$REGION 'TKBPacket'}
function TKBPacket.ToHexString: string;
begin
  Result := IntToHex(ReportID, 2) + ' | ';

  for var I := 0 to MINIKB_PACKET_SIZE - 1 do
  begin
    Result := Result + IntToHex(Data[I], 2) + ' ';
  end;

  Result := Result.TrimRight;
end;
{$ENDREGION}

end.
```

- [ ] **Step 3: `MiniKB.HID.pas` 작성**

Win32 API 선언과 장치 클래스다. `HidD_SetOutputReport` 로 쓰고, 실패 시 `WriteFile` 로 폴백한다 — 원본 앱의 `HidLibrary` 도 같은 순서를 쓴다.

```pascal
unit MiniKB.HID;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  MiniKB.Types;
{$ENDREGION}

type
  /// <summary>키패드 설정용 HID 인터페이스에 대한 연결을 관리한다.</summary>
  TMiniKBDevice = class
  private
    FDevicePath: string;
    FHandle: THandle;
    FOutputReportLength: Integer;
    FReportID: Byte;
    function  FindDevicePath(out APath: string): Boolean;
    function  DetectReportID: Boolean;
    function  RawWrite(const APacket: TKBPacket): Boolean;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>장치를 찾아 열고 ReportID를 탐지한다.</summary>
    /// <returns>연결과 ReportID 탐지에 모두 성공하면 True.</returns>
    function  Connect: Boolean;
    /// <summary>열려 있는 핸들을 닫는다. 연결되어 있지 않으면 아무 동작도 하지 않는다.</summary>
    procedure Disconnect;
    /// <summary>현재 장치가 열려 있는지 여부.</summary>
    function  IsConnected: Boolean;
    /// <summary>패킷 하나를 장치로 전송한다.</summary>
    /// <param name="APacket">전송할 패킷. ReportID 필드는 무시되고 탐지된 값이 사용된다.</param>
    /// <returns>전송에 성공하면 True.</returns>
    /// <exception cref="EHIDDeviceNotFound">장치가 열려 있지 않은 경우 발생</exception>
    function  WritePacket(const APacket: TKBPacket): Boolean;

    /// <summary>연결된 장치의 디바이스 경로. 미연결 시 빈 문자열.</summary>
    property DevicePath: string read FDevicePath;
    /// <summary>탐지된 ReportID (0 / 2 / 3 중 하나).</summary>
    property ReportID: Byte read FReportID;
  end;

implementation

{$REGION 'uses'}
uses
  SCLog;
{$ENDREGION}

const
  SETUPAPI = 'setupapi.dll';
  HIDDLL = 'hid.dll';

  DIGCF_PRESENT = $00000002;
  DIGCF_DEVICEINTERFACE = $00000010;

type
  TGUID_ = TGUID;

  SP_DEVICE_INTERFACE_DATA = record
    cbSize: DWORD;
    InterfaceClassGuid: TGUID;
    Flags: DWORD;
    Reserved: PULONG;
  end;

  PSP_DEVICE_INTERFACE_DETAIL_DATA = ^SP_DEVICE_INTERFACE_DETAIL_DATA;
  SP_DEVICE_INTERFACE_DETAIL_DATA = record
    cbSize: DWORD;
    DevicePath: array[0..0] of Char;
  end;

  HIDD_ATTRIBUTES = record
    Size: DWORD;
    VendorID: Word;
    ProductID: Word;
    VersionNumber: Word;
  end;

  HIDP_CAPS = record
    Usage: Word;
    UsagePage: Word;
    InputReportByteLength: Word;
    OutputReportByteLength: Word;
    FeatureReportByteLength: Word;
    Reserved: array[0..16] of Word;
    NumberLinkCollectionNodes: Word;
    NumberInputButtonCaps: Word;
    NumberInputValueCaps: Word;
    NumberInputDataIndices: Word;
    NumberOutputButtonCaps: Word;
    NumberOutputValueCaps: Word;
    NumberOutputDataIndices: Word;
    NumberFeatureButtonCaps: Word;
    NumberFeatureValueCaps: Word;
    NumberFeatureDataIndices: Word;
  end;

function SetupDiGetClassDevs(ClassGuid: PGUID; Enumerator: PChar; hwndParent: HWND;
  Flags: DWORD): THandle; stdcall; external SETUPAPI name 'SetupDiGetClassDevsW';
function SetupDiEnumDeviceInterfaces(DeviceInfoSet: THandle; DeviceInfoData: Pointer;
  const InterfaceClassGuid: TGUID; MemberIndex: DWORD;
  var DeviceInterfaceData: SP_DEVICE_INTERFACE_DATA): BOOL; stdcall; external SETUPAPI;
function SetupDiGetDeviceInterfaceDetail(DeviceInfoSet: THandle;
  var DeviceInterfaceData: SP_DEVICE_INTERFACE_DATA;
  DeviceInterfaceDetailData: PSP_DEVICE_INTERFACE_DETAIL_DATA;
  DeviceInterfaceDetailDataSize: DWORD; RequiredSize: PDWORD;
  Device: Pointer): BOOL; stdcall; external SETUPAPI name 'SetupDiGetDeviceInterfaceDetailW';
function SetupDiDestroyDeviceInfoList(DeviceInfoSet: THandle): BOOL; stdcall; external SETUPAPI;

procedure HidD_GetHidGuid(var HidGuid: TGUID); stdcall; external HIDDLL;
function HidD_GetAttributes(HidDeviceObject: THandle;
  var Attributes: HIDD_ATTRIBUTES): BOOL; stdcall; external HIDDLL;
function HidD_GetPreparsedData(HidDeviceObject: THandle;
  var PreparsedData: Pointer): BOOL; stdcall; external HIDDLL;
function HidD_FreePreparsedData(PreparsedData: Pointer): BOOL; stdcall; external HIDDLL;
function HidD_SetOutputReport(HidDeviceObject: THandle; ReportBuffer: Pointer;
  ReportBufferLength: ULONG): BOOL; stdcall; external HIDDLL;
function HidP_GetCaps(PreparsedData: Pointer; var Capabilities: HIDP_CAPS): NTSTATUS;
  stdcall; external HIDDLL;

{$REGION 'TMiniKBDevice'}
constructor TMiniKBDevice.Create;
begin
  inherited Create;
  FHandle := INVALID_HANDLE_VALUE;
  FReportID := 0;
  FOutputReportLength := 0;
end;

destructor TMiniKBDevice.Destroy;
begin
  Disconnect;
  inherited Destroy;
end;

function TMiniKBDevice.Connect: Boolean;
begin
  Disconnect;

  var LPath := '';
  if not FindDevicePath(LPath) then
  begin
    TSCLog.Instance.Warn('설정용 HID 인터페이스를 찾지 못했습니다 (VID_1189 mi_01)', 'HID');
    Exit(False);
  end;

  FHandle := CreateFile(PChar(LPath), GENERIC_READ or GENERIC_WRITE,
    FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING, 0, 0);
  if FHandle = INVALID_HANDLE_VALUE then
  begin
    TSCLog.Instance.Error(Format('장치 열기 실패: %s (오류 %d)', [LPath, GetLastError]), 'HID');
    Exit(False);
  end;

  FDevicePath := LPath;

  var LPreparsed: Pointer := nil;
  if HidD_GetPreparsedData(FHandle, LPreparsed) then
  begin
    try
      var LCaps: HIDP_CAPS;
      FillChar(LCaps, SizeOf(LCaps), 0);
      HidP_GetCaps(LPreparsed, LCaps);
      FOutputReportLength := LCaps.OutputReportByteLength;
    finally
      HidD_FreePreparsedData(LPreparsed);
    end;
  end;

  if FOutputReportLength <= 0 then
  begin
    // 리포트 길이를 못 얻으면 원본 앱과 동일하게 65바이트로 가정한다
    FOutputReportLength := 65;
  end;

  TSCLog.Instance.Info(Format('장치 연결: %s (OutputReportLength=%d)',
    [FDevicePath, FOutputReportLength]), 'HID');

  Result := DetectReportID;
  if not Result then
  begin
    TSCLog.Instance.Error('ReportID 탐지 실패 — 0/2/3 모두 응답하지 않았습니다', 'HID');
    Disconnect;
  end;
end;

function TMiniKBDevice.DetectReportID: Boolean;
const
  CANDIDATES: array[0..2] of Byte = (0, 2, 3);
begin
  var LPacket: TKBPacket;
  FillChar(LPacket, SizeOf(LPacket), 0);

  for var I := Low(CANDIDATES) to High(CANDIDATES) do
  begin
    LPacket.ReportID := CANDIDATES[I];
    if RawWrite(LPacket) then
    begin
      FReportID := CANDIDATES[I];
      TSCLog.Instance.Info(Format('ReportID 탐지 성공: %d', [FReportID]), 'HID');
      Exit(True);
    end;
  end;

  Result := False;
end;

procedure TMiniKBDevice.Disconnect;
begin
  if FHandle <> INVALID_HANDLE_VALUE then
  begin
    CloseHandle(FHandle);
    FHandle := INVALID_HANDLE_VALUE;
    TSCLog.Instance.Info('장치 연결 해제', 'HID');
  end;

  FDevicePath := '';
  FOutputReportLength := 0;
end;

function TMiniKBDevice.FindDevicePath(out APath: string): Boolean;
begin
  APath := '';
  Result := False;

  var LHidGuid: TGUID;
  HidD_GetHidGuid(LHidGuid);

  var LInfoSet := SetupDiGetClassDevs(@LHidGuid, nil, 0, DIGCF_PRESENT or DIGCF_DEVICEINTERFACE);
  if LInfoSet = THandle(-1) then
  begin
    Exit;
  end;

  try
    var LIndex: DWORD := 0;
    var LInterfaceData: SP_DEVICE_INTERFACE_DATA;
    FillChar(LInterfaceData, SizeOf(LInterfaceData), 0);
    LInterfaceData.cbSize := SizeOf(SP_DEVICE_INTERFACE_DATA);

    while SetupDiEnumDeviceInterfaces(LInfoSet, nil, LHidGuid, LIndex, LInterfaceData) do
    begin
      Inc(LIndex);

      var LRequired: DWORD := 0;
      SetupDiGetDeviceInterfaceDetail(LInfoSet, LInterfaceData, nil, 0, @LRequired, nil);
      if LRequired = 0 then
      begin
        Continue;
      end;

      var LBuffer := GetMemory(LRequired);
      try
        var LDetail := PSP_DEVICE_INTERFACE_DETAIL_DATA(LBuffer);
        // cbSize 는 구조체 자체 크기이지 버퍼 크기가 아니다.
        // Win64 는 정렬 때문에 8, Win32 는 6 — SizeOf 로 두면 플랫폼이 알아서 맞춘다.
        // (SizeOf(DWORD) + SizeOf(Char) 로 계산하면 Win64 에서 6 이 나와 API 가
        //  ERROR_INVALID_PARAMETER 로 거부한다)
        LDetail^.cbSize := SizeOf(SP_DEVICE_INTERFACE_DETAIL_DATA);
        if not SetupDiGetDeviceInterfaceDetail(LInfoSet, LInterfaceData, LDetail,
          LRequired, nil, nil) then
        begin
          Continue;
        end;

        var LCandidate := string(PChar(@LDetail^.DevicePath[0]));
        if not LCandidate.ToLower.Contains(MINIKB_INTERFACE) then
        begin
          Continue;
        end;

        var LHandle := CreateFile(PChar(LCandidate), GENERIC_READ or GENERIC_WRITE,
          FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING, 0, 0);
        if LHandle = INVALID_HANDLE_VALUE then
        begin
          Continue;
        end;

        try
          var LAttrs: HIDD_ATTRIBUTES;
          FillChar(LAttrs, SizeOf(LAttrs), 0);
          LAttrs.Size := SizeOf(LAttrs);
          if HidD_GetAttributes(LHandle, LAttrs)
            and (LAttrs.VendorID = MINIKB_VID)
            and (LAttrs.ProductID = MINIKB_PID) then
          begin
            APath := LCandidate;
            Result := True;
            Break;
          end;
        finally
          CloseHandle(LHandle);
        end;
      finally
        FreeMemory(LBuffer);
      end;
    end;
  finally
    SetupDiDestroyDeviceInfoList(LInfoSet);
  end;
end;

function TMiniKBDevice.IsConnected: Boolean;
begin
  Result := FHandle <> INVALID_HANDLE_VALUE;
end;

function TMiniKBDevice.RawWrite(const APacket: TKBPacket): Boolean;
begin
  if not IsConnected then
  begin
    Exit(False);
  end;

  var LBuffer: TArray<Byte>;
  SetLength(LBuffer, FOutputReportLength);
  FillChar(LBuffer[0], FOutputReportLength, 0);

  LBuffer[0] := APacket.ReportID;
  for var I := 0 to MINIKB_PACKET_SIZE - 1 do
  begin
    LBuffer[I + 1] := APacket.Data[I];
  end;

  // 이 장치는 SET_REPORT 컨트롤 전송을 받지 않는다 — HidD_SetOutputReport 는 항상
  // 실패하고 인터럽트 아웃 엔드포인트(WriteFile)로만 응답한다. 원본 제조사 앱이 쓰는
  // HidLibrary 도 WriteFile 경로다. 실측 근거는 설계 스펙 2.2.1 절 참조.
  var LWritten: DWORD := 0;
  Result := WriteFile(FHandle, LBuffer[0], FOutputReportLength, LWritten, nil);

  if not Result then
  begin
    // 다른 세대 펌웨어를 위한 폴백
    Result := HidD_SetOutputReport(FHandle, @LBuffer[0], FOutputReportLength);
  end;
end;

function TMiniKBDevice.WritePacket(const APacket: TKBPacket): Boolean;
begin
  if not IsConnected then
  begin
    raise EHIDDeviceNotFound.Create('장치가 연결되어 있지 않아 패킷을 전송할 수 없습니다');
  end;

  var LPacket := APacket;
  LPacket.ReportID := FReportID;

  Result := RawWrite(LPacket);
  if not Result then
  begin
    TSCLog.Instance.Error(Format('패킷 전송 실패: %s (오류 %d)',
      [LPacket.ToHexString, GetLastError]), 'HID');
  end;
end;
{$ENDREGION}

end.
```

- [ ] **Step 4: `Main.pas` / `Main.dfm` 최소 골격 작성**

이 태스크에서는 연결 상태와 ReportID, 그리고 로그만 보여준다. 본격적인 UI는 Task 5에서 만든다.

`Main.dfm` 는 `TMemo`(`memoLog`), `TLabel`(`lblStatus`), `TButton`(`btnConnect`) 세 컨트롤만 배치한다.

```pascal
unit Main;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  MiniKB.Types,
  MiniKB.HID;
{$ENDREGION}

type
  TfrmMain = class(TForm)
    btnConnect: TButton;
    lblStatus: TLabel;
    memoLog: TMemo;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure btnConnectClick(Sender: TObject);
  private
    FDevice: TMiniKBDevice;
    procedure Log(const AText: string);
    procedure UpdateDeviceStatus;
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.dfm}

{$REGION 'uses'}
uses
  SCLog;
{$ENDREGION}

{$REGION 'TfrmMain'}
procedure TfrmMain.btnConnectClick(Sender: TObject);
begin
  if FDevice.Connect then
  begin
    Log(Format('연결 성공. ReportID=%d', [FDevice.ReportID]));
    Log('경로: ' + FDevice.DevicePath);
  end
  else
  begin
    Log('연결 실패 — 키패드가 꽂혀 있는지 확인하세요');
  end;

  UpdateDeviceStatus;
end;

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  FDevice := TMiniKBDevice.Create;
  UpdateDeviceStatus;
end;

procedure TfrmMain.FormDestroy(Sender: TObject);
begin
  FreeAndNil(FDevice);
end;

procedure TfrmMain.Log(const AText: string);
begin
  memoLog.Lines.Add(AText);
end;

procedure TfrmMain.UpdateDeviceStatus;
begin
  if FDevice.IsConnected then
  begin
    lblStatus.Caption := Format('연결됨 (ReportID %d)', [FDevice.ReportID]);
  end
  else
  begin
    lblStatus.Caption := '연결 안 됨';
  end;
end;
{$ENDREGION}

end.
```

- [ ] **Step 5: `HIDKeyboard.dpr` 작성**

```pascal
program HIDKeyboard;

uses
  Vcl.Forms,
  Main in 'src\Main.pas' {frmMain},
  MiniKB.Types in 'src\MiniKB.Types.pas',
  MiniKB.HID in 'src\MiniKB.HID.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TfrmMain, frmMain);
  Application.Run;
end.
```

- [ ] **Step 6: 컴파일**

```
"C:/Program Files (x86)/Embarcadero/Studio/37.0/bin/dcc64.exe" -B \
  -U"C:\works\COMPONENT\core\src" -NSSystem;Winapi;Vcl;Data \
  -E"C:\works\Projects\HIDKeyboard\bin" HIDKeyboard.dpr
```

Expected: 오류 없이 `bin\HIDKeyboard.exe` 생성. 경고가 나오면 해결하고 넘어간다 (`{$WARN}` 전역 억제 금지).

- [ ] **Step 7: 실장치 확인 — 스펙 8.2 확정**

키패드를 연결한 상태로 `bin\HIDKeyboard.exe` 를 실행하고 `[연결]` 을 누른다.

Expected: "연결 성공. ReportID=N" 이 표시된다.

**확인된 N 값을 스펙 문서 2.2절과 8.2절에 기록한다.** 이 값이 이후 멀티미디어 인코딩 분기를 결정한다.

연결에 실패하면 로그를 보고 원인을 좁힌다. 경로를 못 찾으면 `FindDevicePath` 의 `mi_01` 필터를, 열기에 실패하면 다른 프로세스(원본 앱)가 점유 중인지 확인한다.

- [ ] **Step 8: 커밋**

```bash
git add -A
git commit -m "feat: HID 장치 연결 계층과 프로젝트 골격

setupapi/hid.dll 을 직접 선언해 VID_1189 의 mi_01 인터페이스를 찾아
열고, ReportID 를 0/2/3 순으로 탐지한다."
```

---

### Task 2: 패킷 조립과 키코드 테이블

`TProfile` 을 패킷 목록으로 바꾸는 순수 함수 계층. 장치 없이 드라이런 로그로 검증한다.

**Files:**
- Create: `src\MiniKB.KeyCodes.pas`
- Create: `src\MiniKB.Model.pas`
- Create: `src\MiniKB.Protocol.pas`
- Modify: `src\Main.pas` (드라이런 버튼 추가), `src\Main.dfm`
- Modify: `HIDKeyboard.dpr` (유닛 등록)

**Interfaces:**
- Consumes: `TKBPacket`, `TKeyActionType`, `MAX_LAYERS`, `MAX_KEY_STEPS` (Task 1)
- Produces:
  - `TKeyStep = record Mods: Byte; Code: Byte; end`
  - `TKeyBinding` 클래스 — `ActionType: TKeyActionType`, `Steps: TArray<TKeyStep>`
  - `TProfile` 클래스 — `Name: string`, `LayoutID: string`, `Binding[ALayer, AKeyNum]: TKeyBinding`, `SetBinding`, `ClearBinding`
  - `TMiniKBProtocol.BuildAll(const AProfile: TProfile; const AKeyNumbers: TArray<Byte>): TArray<TKBPacket>`
  - `TMiniKBProtocol.BuildFlashSave: TKBPacket`
  - `TMiniKBProtocol.BuildLayerSwitch(ALayer: Byte): TKBPacket`
  - `TMiniKBProtocol.BuildPing: TKBPacket`
  - `TKeyCodes.KeyboardEntries` / `.MediaEntries` / `.MouseEntries`: `TArray<TKeyCodeEntry>`
  - `TKeyCodeEntry = record Code: Byte; Name: string; end`
  - `MOD_CTRL = $01`, `MOD_SHIFT = $02`, `MOD_ALT = $04`, `MOD_WIN = $08`

- [ ] **Step 1: `MiniKB.KeyCodes.pas` 작성**

표준 HID Keyboard Usage ID 테이블이다. 값은 USB HID Usage Tables 사양의 Keyboard/Keypad Page(0x07)를 따른다.

```pascal
unit MiniKB.KeyCodes;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  MOD_CTRL = $01;
  MOD_SHIFT = $02;
  MOD_ALT = $04;
  MOD_WIN = $08;

type
  /// <summary>키코드 하나와 그 표시 이름의 쌍.</summary>
  TKeyCodeEntry = record
    Code: Byte;
    Name: string;
  end;

  /// <summary>키타입별 선택 가능한 키코드 목록을 제공한다.</summary>
  TKeyCodes = class
  public
    /// <summary>키보드 usage code 전체 목록을 반환한다.</summary>
    class function KeyboardEntries: TArray<TKeyCodeEntry>; static;
    /// <summary>멀티미디어 키 목록을 반환한다.</summary>
    class function MediaEntries: TArray<TKeyCodeEntry>; static;
    /// <summary>마우스 동작 목록을 반환한다.</summary>
    class function MouseEntries: TArray<TKeyCodeEntry>; static;
    /// <summary>지정한 타입의 코드에 대응하는 표시 이름을 반환한다. 없으면 16진 표기를 반환한다.</summary>
    class function NameOf(const AEntries: TArray<TKeyCodeEntry>; ACode: Byte): string; static;
    /// <summary>modifier 비트마스크를 'Ctrl+Shift' 형태의 문자열로 변환한다.</summary>
    class function ModsToString(AMods: Byte): string; static;
    /// <summary>Windows 가상 키 코드를 HID usage code 로 변환한다. 대응이 없으면 0.</summary>
    class function VKeyToUsage(AVirtualKey: Word): Byte; static;
  end;

implementation

{$REGION 'TKeyCodes'}
class function TKeyCodes.KeyboardEntries: TArray<TKeyCodeEntry>;

  function E(ACode: Byte; const AName: string): TKeyCodeEntry;
  begin
    Result.Code := ACode;
    Result.Name := AName;
  end;

begin
  Result := [
    E($04, 'A'), E($05, 'B'), E($06, 'C'), E($07, 'D'), E($08, 'E'),
    E($09, 'F'), E($0A, 'G'), E($0B, 'H'), E($0C, 'I'), E($0D, 'J'),
    E($0E, 'K'), E($0F, 'L'), E($10, 'M'), E($11, 'N'), E($12, 'O'),
    E($13, 'P'), E($14, 'Q'), E($15, 'R'), E($16, 'S'), E($17, 'T'),
    E($18, 'U'), E($19, 'V'), E($1A, 'W'), E($1B, 'X'), E($1C, 'Y'),
    E($1D, 'Z'),
    E($1E, '1'), E($1F, '2'), E($20, '3'), E($21, '4'), E($22, '5'),
    E($23, '6'), E($24, '7'), E($25, '8'), E($26, '9'), E($27, '0'),
    E($28, 'Enter'), E($29, 'Esc'), E($2A, 'Backspace'), E($2B, 'Tab'),
    E($2C, 'Space'), E($2D, '-'), E($2E, '='), E($2F, '['), E($30, ']'),
    E($31, '\'), E($33, ';'), E($34, ''''), E($35, '`'), E($36, ','),
    E($37, '.'), E($38, '/'), E($39, 'CapsLock'),
    E($3A, 'F1'), E($3B, 'F2'), E($3C, 'F3'), E($3D, 'F4'), E($3E, 'F5'),
    E($3F, 'F6'), E($40, 'F7'), E($41, 'F8'), E($42, 'F9'), E($43, 'F10'),
    E($44, 'F11'), E($45, 'F12'),
    E($46, 'PrintScreen'), E($47, 'ScrollLock'), E($48, 'Pause'),
    E($49, 'Insert'), E($4A, 'Home'), E($4B, 'PageUp'), E($4C, 'Delete'),
    E($4D, 'End'), E($4E, 'PageDown'),
    E($4F, 'Right'), E($50, 'Left'), E($51, 'Down'), E($52, 'Up'),
    E($68, 'F13'), E($69, 'F14'), E($6A, 'F15'), E($6B, 'F16'),
    E($6C, 'F17'), E($6D, 'F18'), E($6E, 'F19'), E($6F, 'F20'),
    E($70, 'F21'), E($71, 'F22'), E($72, 'F23'), E($73, 'F24')
  ];
end;

class function TKeyCodes.MediaEntries: TArray<TKeyCodeEntry>;

  function E(ACode: Byte; const AName: string): TKeyCodeEntry;
  begin
    Result.Code := ACode;
    Result.Name := AName;
  end;

begin
  // 코드값은 Task 7 에서 실장치로 확정한다. 여기서는 원본 앱이 사용한 값을 쓴다.
  Result := [
    E($01, '재생/일시정지'),
    E($02, '다음 곡'),
    E($03, '이전 곡'),
    E($04, '정지'),
    E($05, '음소거'),
    E($06, '볼륨 증가'),
    E($07, '볼륨 감소')
  ];
end;

class function TKeyCodes.MouseEntries: TArray<TKeyCodeEntry>;

  function E(ACode: Byte; const AName: string): TKeyCodeEntry;
  begin
    Result.Code := ACode;
    Result.Name := AName;
  end;

begin
  Result := [
    E($01, '왼쪽 버튼'),
    E($02, '오른쪽 버튼'),
    E($03, '가운데 버튼'),
    E($04, '휠 위로'),
    E($05, '휠 아래로')
  ];
end;

class function TKeyCodes.ModsToString(AMods: Byte): string;
begin
  Result := '';

  if (AMods and MOD_CTRL) <> 0 then
  begin
    Result := Result + 'Ctrl+';
  end;

  if (AMods and MOD_SHIFT) <> 0 then
  begin
    Result := Result + 'Shift+';
  end;

  if (AMods and MOD_ALT) <> 0 then
  begin
    Result := Result + 'Alt+';
  end;

  if (AMods and MOD_WIN) <> 0 then
  begin
    Result := Result + 'Win+';
  end;
end;

class function TKeyCodes.NameOf(const AEntries: TArray<TKeyCodeEntry>; ACode: Byte): string;
begin
  for var LEntry in AEntries do
  begin
    if LEntry.Code = ACode then
    begin
      Exit(LEntry.Name);
    end;
  end;

  Result := '0x' + IntToHex(ACode, 2);
end;

class function TKeyCodes.VKeyToUsage(AVirtualKey: Word): Byte;
begin
  case AVirtualKey of
    Ord('A')..Ord('Z'):
      Result := $04 + (AVirtualKey - Ord('A'));
    Ord('1')..Ord('9'):
      Result := $1E + (AVirtualKey - Ord('1'));
    Ord('0'):
      Result := $27;
    $70..$7B:  // VK_F1..VK_F12
      Result := $3A + (AVirtualKey - $70);
    $7C..$87:  // VK_F13..VK_F24
      Result := $68 + (AVirtualKey - $7C);
    $0D:       // VK_RETURN
      Result := $28;
    $1B:       // VK_ESCAPE
      Result := $29;
    $08:       // VK_BACK
      Result := $2A;
    $09:       // VK_TAB
      Result := $2B;
    $20:       // VK_SPACE
      Result := $2C;
    $2D:       // VK_INSERT
      Result := $49;
    $24:       // VK_HOME
      Result := $4A;
    $21:       // VK_PRIOR
      Result := $4B;
    $2E:       // VK_DELETE
      Result := $4C;
    $23:       // VK_END
      Result := $4D;
    $22:       // VK_NEXT
      Result := $4E;
    $27:       // VK_RIGHT
      Result := $4F;
    $25:       // VK_LEFT
      Result := $50;
    $28:       // VK_DOWN
      Result := $51;
    $26:       // VK_UP
      Result := $52;
  else
    Result := 0;
  end;
end;
{$ENDREGION}

end.
```

- [ ] **Step 2: `MiniKB.Model.pas` 작성**

```pascal
unit MiniKB.Model;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  MiniKB.Types;
{$ENDREGION}

type
  /// <summary>매크로 한 단계. modifier 조합과 키코드 하나로 이루어진다.</summary>
  TKeyStep = record
    Mods: Byte;
    Code: Byte;
  end;

  /// <summary>키 하나에 할당된 동작.</summary>
  TKeyBinding = class
  private
    FActionType: TKeyActionType;
    FSteps: TArray<TKeyStep>;
  public
    /// <summary>단계를 하나 추가한다. 이미 MAX_KEY_STEPS 개면 아무 동작도 하지 않는다.</summary>
    /// <param name="AMods">modifier 비트마스크</param>
    /// <param name="ACode">HID usage code</param>
    procedure AddStep(AMods: Byte; ACode: Byte);
    /// <summary>지정 인덱스의 단계를 제거한다. 범위를 벗어나면 아무 동작도 하지 않는다.</summary>
    procedure RemoveStep(AIndex: Integer);
    /// <summary>모든 단계를 제거한다.</summary>
    procedure ClearSteps;
    /// <summary>이 바인딩의 사본을 만들어 반환한다. 호출자가 해제 책임을 진다.</summary>
    function  Clone: TKeyBinding;

    /// <summary>동작의 종류.</summary>
    property ActionType: TKeyActionType read FActionType write FActionType;
    /// <summary>매크로 단계 목록. 최대 MAX_KEY_STEPS 개.</summary>
    property Steps: TArray<TKeyStep> read FSteps write FSteps;
  end;

  /// <summary>레이어별 키 매핑 전체를 담는 프로파일.</summary>
  TProfile = class
  private
    FLayoutID: string;
    FName: string;
    FBindings: TObjectDictionary<Integer, TKeyBinding>;
    function  MakeKey(ALayer: Byte; AKeyNum: Byte): Integer;
    function  GetBinding(ALayer: Byte; AKeyNum: Byte): TKeyBinding;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>지정 위치의 바인딩을 설정한다. 기존 값이 있으면 해제 후 대체한다.</summary>
    /// <param name="ALayer">레이어 번호 (1 ~ MAX_LAYERS)</param>
    /// <param name="AKeyNum">키 번호</param>
    /// <param name="ABinding">설정할 바인딩. 소유권이 프로파일로 넘어간다</param>
    procedure SetBinding(ALayer: Byte; AKeyNum: Byte; ABinding: TKeyBinding);
    /// <summary>지정 위치의 바인딩을 제거한다.</summary>
    procedure ClearBinding(ALayer: Byte; AKeyNum: Byte);
    /// <summary>모든 바인딩을 제거한다.</summary>
    procedure ClearAll;

    /// <summary>지정 위치의 바인딩. 없으면 nil.</summary>
    property Binding[ALayer: Byte; AKeyNum: Byte]: TKeyBinding read GetBinding;
    /// <summary>물리 배치 식별자 (예: '6key-1knob').</summary>
    property LayoutID: string read FLayoutID write FLayoutID;
    /// <summary>프로파일 이름.</summary>
    property Name: string read FName write FName;
  end;

implementation

{$REGION 'TKeyBinding'}
procedure TKeyBinding.AddStep(AMods: Byte; ACode: Byte);
begin
  if Length(FSteps) >= MAX_KEY_STEPS then
  begin
    Exit;
  end;

  var LStep: TKeyStep;
  LStep.Mods := AMods;
  LStep.Code := ACode;
  FSteps := FSteps + [LStep];
end;

procedure TKeyBinding.ClearSteps;
begin
  SetLength(FSteps, 0);
end;

function TKeyBinding.Clone: TKeyBinding;
begin
  Result := TKeyBinding.Create;
  Result.ActionType := FActionType;
  Result.Steps := Copy(FSteps);
end;

procedure TKeyBinding.RemoveStep(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(FSteps)) then
  begin
    Exit;
  end;

  Delete(FSteps, AIndex, 1);
end;
{$ENDREGION}

{$REGION 'TProfile'}
constructor TProfile.Create;
begin
  inherited Create;
  FBindings := TObjectDictionary<Integer, TKeyBinding>.Create([doOwnsValues]);
  FLayoutID := '6key-1knob';
  FName := '새 프로파일';
end;

destructor TProfile.Destroy;
begin
  FreeAndNil(FBindings);
  inherited Destroy;
end;

procedure TProfile.ClearAll;
begin
  FBindings.Clear;
end;

procedure TProfile.ClearBinding(ALayer: Byte; AKeyNum: Byte);
begin
  FBindings.Remove(MakeKey(ALayer, AKeyNum));
end;

function TProfile.GetBinding(ALayer: Byte; AKeyNum: Byte): TKeyBinding;
begin
  if not FBindings.TryGetValue(MakeKey(ALayer, AKeyNum), Result) then
  begin
    Result := nil;
  end;
end;

function TProfile.MakeKey(ALayer: Byte; AKeyNum: Byte): Integer;
begin
  Result := (ALayer shl 8) or AKeyNum;
end;

procedure TProfile.SetBinding(ALayer: Byte; AKeyNum: Byte; ABinding: TKeyBinding);
begin
  FBindings.AddOrSetValue(MakeKey(ALayer, AKeyNum), ABinding);
end;
{$ENDREGION}

end.
```

- [ ] **Step 3: `MiniKB.Protocol.pas` 작성**

스펙 2.3 / 2.6 과 4.2(전량 덮어쓰기)를 그대로 구현한다.

```pascal
unit MiniKB.Protocol;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  MiniKB.Types,
  MiniKB.Model;
{$ENDREGION}

type
  /// <summary>프로파일을 장치 전송용 패킷 목록으로 변환한다. 장치에 의존하지 않는다.</summary>
  TMiniKBProtocol = class
  public
    /// <summary>프로파일 전체를 전송 순서대로 패킷 목록으로 만든다.</summary>
    /// <remarks>
    /// 레이어마다 레이어 전환 패킷을 앞세우고, 지정된 모든 키 번호에 대해 패킷을 만든다.
    /// 바인딩이 없는 키에는 빈 키 패킷을 넣어 장치에 남은 이전 설정을 지운다.
    /// 플래시 저장 패킷은 포함하지 않는다 — 호출자가 BuildFlashSave 로 별도 전송한다.
    /// </remarks>
    /// <param name="AProfile">변환할 프로파일</param>
    /// <param name="AKeyNumbers">덮어쓸 대상 키 번호 목록</param>
    /// <returns>전송 순서대로 정렬된 패킷 배열</returns>
    class function BuildAll(const AProfile: TProfile;
      const AKeyNumbers: TArray<Byte>): TArray<TKBPacket>; static;
    /// <summary>키 하나에 대한 패킷들을 만든다. 단계 수만큼 패킷이 생성된다.</summary>
    class function BuildKey(const ABinding: TKeyBinding; ALayer: Byte;
      AKeyNum: Byte): TArray<TKBPacket>; static;
    /// <summary>매핑을 지우는 빈 키 패킷을 만든다.</summary>
    class function BuildEmptyKey(ALayer: Byte; AKeyNum: Byte): TKBPacket; static;
    /// <summary>레이어 전환 패킷(0xA1)을 만든다.</summary>
    class function BuildLayerSwitch(ALayer: Byte): TKBPacket; static;
    /// <summary>플래시 저장 패킷(0xAA 0xAA)을 만든다.</summary>
    class function BuildFlashSave: TKBPacket; static;
    /// <summary>핑 패킷(0x00 0x00)을 만든다.</summary>
    class function BuildPing: TKBPacket; static;
  end;

implementation

{$REGION 'TMiniKBProtocol'}
class function TMiniKBProtocol.BuildAll(const AProfile: TProfile;
  const AKeyNumbers: TArray<Byte>): TArray<TKBPacket>;
const
  // 이 장치는 레이어를 지원하지 않는다 — 매핑 저장소가 한 벌뿐이고 0xA1 전환 명령이
  // 무시된다 (실측 근거는 설계 스펙 8.6 절). 3개 레이어를 순회하면 레이어 2·3 의 빈 키
  // 패킷이 레이어 1 에서 방금 쓴 매핑을 덮어써 전부 지운다. 레이어 1 만 전송한다.
  ACTIVE_LAYER = 1;
begin
  Result := [BuildLayerSwitch(ACTIVE_LAYER)];

  for var LKeyNum in AKeyNumbers do
  begin
    var LBinding := AProfile.Binding[ACTIVE_LAYER, LKeyNum];
    if Assigned(LBinding) and (Length(LBinding.Steps) > 0) then
    begin
      Result := Result + BuildKey(LBinding, ACTIVE_LAYER, LKeyNum);
    end
    else
    begin
      Result := Result + [BuildEmptyKey(ACTIVE_LAYER, LKeyNum)];
    end;
  end;
end;

class function TMiniKBProtocol.BuildEmptyKey(ALayer: Byte; AKeyNum: Byte): TKBPacket;
begin
  // 헤더 패킷만 보내고 순번 1 이후를 보내지 않으면 매핑이 지워진다 (실측 확인).
  // 스펙 2.3.1 참조.
  FillChar(Result, SizeOf(Result), 0);
  Result.Data[0] := AKeyNum;
  Result.Data[1] := (ALayer shl 4) or katKeyboard.ToProtocolCode;
  Result.Data[2] := 1;
  Result.Data[3] := 0;
end;

class function TMiniKBProtocol.BuildFlashSave: TKBPacket;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Data[0] := $AA;
  Result.Data[1] := $AA;
end;

class function TMiniKBProtocol.BuildKey(const ABinding: TKeyBinding; ALayer: Byte;
  AKeyNum: Byte): TArray<TKBPacket>;
begin
  Result := [];

  var LCount := Length(ABinding.Steps);
  if LCount > MAX_KEY_STEPS then
  begin
    LCount := MAX_KEY_STEPS;
  end;

  if LCount = 0 then
  begin
    Exit;
  end;

  var LTypeByte := (ALayer shl 4) or ABinding.ActionType.ToProtocolCode;

  // 순번 0 은 헤더다 — 키코드 자리에 반드시 0 이 들어간다. 실제 키는 순번 1 부터이며,
  // 조합 N 개면 패킷은 N+1 개가 나간다. 헤더를 빼먹으면 장치가 매핑을 지운다.
  // 근거와 실측 결과는 설계 스펙 2.3.1 절 참조.
  var LHeader: TKBPacket;
  FillChar(LHeader, SizeOf(LHeader), 0);
  LHeader.Data[0] := AKeyNum;
  LHeader.Data[1] := LTypeByte;
  LHeader.Data[2] := LCount;
  LHeader.Data[3] := 0;
  LHeader.Data[4] := ABinding.Steps[0].Mods;
  LHeader.Data[5] := 0;

  Result := [LHeader];

  for var I := 0 to LCount - 1 do
  begin
    var LPacket: TKBPacket;
    FillChar(LPacket, SizeOf(LPacket), 0);
    LPacket.Data[0] := AKeyNum;
    LPacket.Data[1] := LTypeByte;
    LPacket.Data[2] := LCount;
    LPacket.Data[3] := I + 1;
    LPacket.Data[4] := ABinding.Steps[I].Mods;
    LPacket.Data[5] := ABinding.Steps[I].Code;

    Result := Result + [LPacket];
  end;
end;

class function TMiniKBProtocol.BuildLayerSwitch(ALayer: Byte): TKBPacket;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Data[0] := $A1;

  if ALayer = 0 then
  begin
    Result.Data[1] := 1;
  end
  else
  begin
    Result.Data[1] := ALayer;
  end;
end;

class function TMiniKBProtocol.BuildPing: TKBPacket;
begin
  FillChar(Result, SizeOf(Result), 0);
end;
{$ENDREGION}

end.
```

- [ ] **Step 4: `Main.pas` 에 드라이런 확인 버튼 추가**

`btnDryRun: TButton` 을 `Main.dfm` 에 추가하고 핸들러를 붙인다. 하드코딩된 바인딩으로 패킷을 만들어 로그에 찍는다.

```pascal
procedure TfrmMain.btnDryRunClick(Sender: TObject);
begin
  var LProfile := TProfile.Create;
  try
    var LBinding := TKeyBinding.Create;
    LBinding.ActionType := katKeyboard;
    LBinding.AddStep(MOD_CTRL or MOD_SHIFT, $16);  // Ctrl+Shift+S
    LProfile.SetBinding(1, 1, LBinding);

    var LPackets := TMiniKBProtocol.BuildAll(LProfile, [1, 2, 3, 4, 5, 6, 13, 14, 15]);

    memoLog.Lines.BeginUpdate;
    try
      Log(Format('--- 드라이런: 패킷 %d 개 ---', [Length(LPackets)]));
      for var LPacket in LPackets do
      begin
        Log(LPacket.ToHexString);
      end;
    finally
      memoLog.Lines.EndUpdate;
    end;
  finally
    LProfile.Free;
  end;
end;
```

`Main.pas` 의 `implementation` 쪽 `uses` 에 `MiniKB.Model`, `MiniKB.Protocol`, `MiniKB.KeyCodes` 를 추가한다.

- [ ] **Step 5: 컴파일 및 드라이런 확인**

Task 1 Step 6 과 같은 명령으로 컴파일한 뒤 실행해 `[드라이런]` 을 누른다.

Expected: 패킷 30개(3레이어 × (전환 1 + 키 9))가 출력되고, 첫 레이어의 첫 키 패킷이 다음과 같아야 한다.

```
00 | A1 01 00 00 00 00 00 00     ← 레이어 1 전환
00 | 01 11 01 00 03 16 00 00     ← KEY1, 레이어1|키보드, 1단계, 0번, Ctrl+Shift, S
00 | 02 11 00 00 00 00 00 00     ← KEY2, 빈 키
```

`Data[1]` 이 `$11` 인 것을 반드시 확인한다 — 상위 니블이 레이어 1, 하위 니블이 키타입 1이다. 다르면 `BuildKey` 의 시프트를 점검한다.

- [ ] **Step 6: 커밋**

```bash
git add -A
git commit -m "feat: 패킷 조립 계층과 키코드 테이블

TProfile 을 전송 순서대로 정렬된 패킷 배열로 변환한다. 레이어 전환을
자동으로 끼워 넣고, 바인딩이 없는 키에는 빈 키 패킷을 넣어 장치에 남은
이전 설정을 지운다."
```

---

### Task 3: 실제 전송과 물리 키 번호 실측

패킷을 실제로 장치에 보내고 플래시에 굽는다. 이 태스크가 끝나면 **스펙 8.1(물리 키 번호 대응, modifier 비트 배치, 빈 키 패킷 동작)이 확정된다.**

**Files:**
- Create: `src\MiniKB.Layout.pas`
- Modify: `src\Main.pas`, `src\Main.dfm`
- Modify: `HIDKeyboard.dpr`

**Interfaces:**
- Consumes: `TMiniKBDevice.WritePacket` (Task 1), `TMiniKBProtocol.BuildAll` / `.BuildFlashSave` (Task 2)
- Produces:
  - `TKeySlot = record KeyNum: Byte; Caption: string; Row: Integer; Col: Integer; IsKnob: Boolean; end`
  - `TMiniKBLayout.SlotsOf(const ALayoutID: string): TArray<TKeySlot>`
  - `TMiniKBLayout.KeyNumbersOf(const ALayoutID: string): TArray<Byte>`
  - `TfrmMain.SendPackets(const APackets: TArray<TKBPacket>): Boolean`

- [ ] **Step 1: `MiniKB.Layout.pas` 작성 (잠정 배치)**

Step 4 실측 전까지는 잠정값이다. `Row`/`Col` 은 0-based 격자 좌표다.

```pascal
unit MiniKB.Layout;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>화면에 배치할 키 하나의 정보.</summary>
  TKeySlot = record
    KeyNum: Byte;
    Caption: string;
    Row: Integer;
    Col: Integer;
    IsKnob: Boolean;
  end;

  /// <summary>물리 배치 정의를 제공한다.</summary>
  TMiniKBLayout = class
  public
    /// <summary>배치 식별자에 해당하는 키 슬롯 목록을 반환한다.</summary>
    /// <param name="ALayoutID">배치 식별자 (예: '6key-1knob')</param>
    /// <returns>슬롯 배열. 알 수 없는 식별자면 빈 배열</returns>
    class function SlotsOf(const ALayoutID: string): TArray<TKeySlot>; static;
    /// <summary>배치에 포함된 키 번호만 추린 배열을 반환한다.</summary>
    class function KeyNumbersOf(const ALayoutID: string): TArray<Byte>; static;
  end;

implementation

{$REGION 'TMiniKBLayout'}
class function TMiniKBLayout.KeyNumbersOf(const ALayoutID: string): TArray<Byte>;
begin
  Result := [];

  for var LSlot in SlotsOf(ALayoutID) do
  begin
    Result := Result + [LSlot.KeyNum];
  end;
end;

class function TMiniKBLayout.SlotsOf(const ALayoutID: string): TArray<TKeySlot>;

  function S(AKeyNum: Byte; const ACaption: string; ARow: Integer; ACol: Integer;
    AIsKnob: Boolean): TKeySlot;
  begin
    Result.KeyNum := AKeyNum;
    Result.Caption := ACaption;
    Result.Row := ARow;
    Result.Col := ACol;
    Result.IsKnob := AIsKnob;
  end;

begin
  if SameText(ALayoutID, '6key-1knob') then
  begin
    // 물리 키 번호와 위치의 대응은 Task 3 Step 4 에서 실측해 확정한다
    Result := [
      S(1, 'KEY1', 0, 0, False),
      S(2, 'KEY2', 0, 1, False),
      S(3, 'KEY3', 0, 2, False),
      S(4, 'KEY4', 1, 0, False),
      S(5, 'KEY5', 1, 1, False),
      S(6, 'KEY6', 1, 2, False),
      S(13, '노브 ◀', 0, 3, True),
      S(14, '노브 ●', 1, 3, True),
      S(15, '노브 ▶', 2, 3, True)
    ];

    Exit;
  end;

  Result := [];
end;
{$ENDREGION}

end.
```

- [ ] **Step 2: `Main.pas` 에 전송 로직 추가**

드라이런 토글과 두 버튼(`btnApply`, `btnFlash`)을 `Main.dfm` 에 추가한다. `chkDryRun: TCheckBox` 도 함께.

```pascal
function TfrmMain.SendPackets(const APackets: TArray<TKBPacket>): Boolean;
begin
  Result := True;

  memoLog.Lines.BeginUpdate;
  try
    for var I := 0 to High(APackets) do
    begin
      Log(APackets[I].ToHexString);

      if chkDryRun.Checked then
      begin
        Continue;
      end;

      if not FDevice.WritePacket(APackets[I]) then
      begin
        Log(Format('!!! %d 번째 패킷에서 전송 실패 — 중단합니다', [I + 1]));
        TSCLog.Instance.Error(Format('전송 중단: %d/%d 번째 패킷 실패',
          [I + 1, Length(APackets)]), 'HID');
        Exit(False);
      end;
    end;
  finally
    memoLog.Lines.EndUpdate;
  end;
end;

procedure TfrmMain.btnApplyClick(Sender: TObject);
begin
  if not chkDryRun.Checked and not FDevice.IsConnected then
  begin
    Log('장치가 연결되어 있지 않습니다');
    Exit;
  end;

  var LKeyNumbers := TMiniKBLayout.KeyNumbersOf(FProfile.LayoutID);
  var LPackets := TMiniKBProtocol.BuildAll(FProfile, LKeyNumbers);

  Log(Format('--- 적용: 패킷 %d 개 ---', [Length(LPackets)]));

  if SendPackets(LPackets) then
  begin
    Log('적용 완료 (휘발성 — 플래시에 저장하려면 [장치에 저장])');
    btnFlash.Enabled := not chkDryRun.Checked;
  end;
end;

procedure TfrmMain.btnFlashClick(Sender: TObject);
begin
  if not FDevice.IsConnected then
  begin
    Log('장치가 연결되어 있지 않습니다');
    Exit;
  end;

  Log('--- 플래시 저장 ---');

  if SendPackets([TMiniKBProtocol.BuildFlashSave]) then
  begin
    Log('플래시 저장 완료');
    btnFlash.Enabled := False;
  end;
end;
```

`FProfile: TProfile` 필드를 추가하고 `FormCreate` 에서 생성, `FormDestroy` 에서 `FreeAndNil` 한다.

- [ ] **Step 3: 컴파일**

Task 1 Step 6 의 명령으로 컴파일한다. Expected: 오류 없음.

- [ ] **Step 4: 실장치 확인 — 스펙 8.1 확정**

**이 단계가 이 태스크의 핵심이다.** 순서대로 진행한다.

먼저 물리 키 번호를 확정한다. 임시 코드로 키 1~6에 F13~F18을 매핑한다 (`btnDryRun` 핸들러를 잠시 고쳐 쓴다).

```pascal
// 실측용 임시 코드 — 확인 후 제거한다
const
  PROBE: array[0..5] of Byte = ($68, $69, $6A, $6B, $6C, $6D);  // F13~F18
begin
  FProfile.ClearAll;

  for var I := 0 to 5 do
  begin
    var LBinding := TKeyBinding.Create;
    LBinding.ActionType := katKeyboard;
    LBinding.AddStep(0, PROBE[I]);
    FProfile.SetBinding(1, I + 1, LBinding);
  end;
end;
```

1. 드라이런을 끄고 `[적용]` → `[장치에 저장]`
2. 메모장을 열고 키패드의 물리 키를 좌상단부터 하나씩 누른다
3. F13~F18 은 메모장에 글자를 남기지 않으므로 **키 입력 확인 도구가 필요하다.** 아무 온라인 키 테스터나 `Get-Content` 대신, 임시로 `Main.dfm` 에 `TEdit` 하나를 두고 `OnKeyDown` 에서 `Key` 값을 로그에 찍는 방법이 가장 확실하다 (VK_F13 = `$7C` ~ VK_F18 = `$81`)
4. 어느 물리 위치에서 어느 F-키가 나오는지 기록하고, `MiniKB.Layout.pas` 의 `Row`/`Col` 을 실제에 맞게 고친다

다음으로 노브 방향을 확인한다. 키 13/14/15 에 F13/F14/F15 를 매핑해 굽고, 좌회전·누르기·우회전을 각각 해본다. `SlotsOf` 의 캡션을 실제에 맞게 고친다.

다음으로 modifier 비트를 확인한다. 키 1에 `MOD_CTRL or MOD_SHIFT` + `$16`(S) 을 매핑해 굽고, 메모장에서 눌러 `Ctrl+Shift+S` 가 동작하는지 본다 (메모장에서는 "다른 이름으로 저장"이 뜬다).

마지막으로 빈 키 패킷을 확인한다. 위 상태에서 키 1 의 바인딩을 지우고 `[적용]` → `[저장]` 한 뒤, 키 1 을 눌러 아무 반응이 없는지 본다.

**네 가지 결과를 모두 스펙 문서 8절에 기록하고, 확정된 값으로 `MiniKB.Layout.pas` 와 `MiniKB.Types` 의 주석을 갱신한다.**

빈 키 패킷이 매핑을 지우지 못하면 `BuildEmptyKey` 를 조정한다. 우선 시도할 대안은 `Data[1]` 의 키타입을 `0` 으로 두는 것, 그다음은 `Data[2]`(조합 개수)를 `1` 로 두고 키코드만 `0` 으로 두는 것이다.

- [ ] **Step 5: 실측용 임시 코드 제거**

Step 4 에서 넣은 임시 코드를 지우고 `btnDryRun` 핸들러를 Task 2 상태로 되돌린다.

- [ ] **Step 6: 커밋**

```bash
git add -A
git commit -m "feat: 실제 전송 경로와 물리 배치 정의

패킷을 장치로 순차 전송하고 실패 시 즉시 중단한다. 플래시 저장을
별도 버튼으로 분리했다. 실측으로 확정한 물리 키 번호 대응을
MiniKB.Layout 에 반영했다."
```

---

### Task 4: 프로파일 파일 입출력

**Files:**
- Create: `src\MiniKB.Profile.pas`
- Modify: `src\Main.pas`, `HIDKeyboard.dpr`

**Interfaces:**
- Consumes: `TProfile`, `TKeyBinding`, `TKeyStep` (Task 2)
- Produces:
  - `TProfileStore.ProfileDir: string`
  - `TProfileStore.List: TArray<string>`
  - `TProfileStore.Load(const AName: string): TProfile`
  - `TProfileStore.Save(const AProfile: TProfile)`
  - `TProfileStore.Delete(const AName: string)`
  - `TProfileStore.Exists(const AName: string): Boolean`

- [ ] **Step 1: `MiniKB.Profile.pas` 작성**

스펙 5절의 JSON 형식을 그대로 구현한다. 타입 문자열은 `keyboard` / `media` / `mouse` / `led`, 키코드는 `MiniKB.KeyCodes` 의 표시 이름이 아니라 **숫자**로 저장한다 — 표시 이름은 UI 사정으로 바뀔 수 있어 파일 호환성을 깨뜨린다.

```pascal
unit MiniKB.Profile;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  MiniKB.Model;
{$ENDREGION}

type
  /// <summary>프로파일을 JSON 파일로 읽고 쓴다.</summary>
  TProfileStore = class
  public
    /// <summary>프로파일이 저장되는 디렉터리 경로. 없으면 생성한다.</summary>
    class function ProfileDir: string; static;
    /// <summary>저장된 프로파일 이름 목록을 반환한다.</summary>
    class function List: TArray<string>; static;
    /// <summary>프로파일을 읽어 반환한다. 호출자가 해제 책임을 진다.</summary>
    /// <param name="AName">프로파일 이름 (확장자 제외)</param>
    /// <returns>읽어들인 프로파일</returns>
    /// <exception cref="EProfileLoadError">파일이 없거나 JSON 파싱에 실패한 경우 발생</exception>
    class function Load(const AName: string): TProfile; static;
    /// <summary>프로파일을 파일로 저장한다. 같은 이름이 있으면 덮어쓴다.</summary>
    class procedure Save(const AProfile: TProfile); static;
    /// <summary>프로파일 파일을 삭제한다. 없으면 아무 동작도 하지 않는다.</summary>
    class procedure Delete(const AName: string); static;
    /// <summary>해당 이름의 프로파일이 존재하는지 여부.</summary>
    class function Exists(const AName: string): Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.JSON,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.ShlObj,
  MiniKB.Types,
  SCLog;
{$ENDREGION}

const
  TYPE_NAMES: array[TKeyActionType] of string = ('keyboard', 'media', 'mouse', 'led');

function ParseActionType(const AText: string): TKeyActionType;
begin
  for var LType := Low(TKeyActionType) to High(TKeyActionType) do
  begin
    if SameText(TYPE_NAMES[LType], AText) then
    begin
      Exit(LType);
    end;
  end;

  Result := katKeyboard;
end;

{$REGION 'TProfileStore'}
class procedure TProfileStore.Delete(const AName: string);
begin
  var LPath := TPath.Combine(ProfileDir, AName + '.json');
  if TFile.Exists(LPath) then
  begin
    TFile.Delete(LPath);
    TSCLog.Instance.Info('프로파일 삭제: ' + AName, 'PROFILE');
  end;
end;

class function TProfileStore.Exists(const AName: string): Boolean;
begin
  Result := TFile.Exists(TPath.Combine(ProfileDir, AName + '.json'));
end;

class function TProfileStore.List: TArray<string>;
begin
  Result := [];

  for var LFile in TDirectory.GetFiles(ProfileDir, '*.json') do
  begin
    Result := Result + [TPath.GetFileNameWithoutExtension(LFile)];
  end;
end;

class function TProfileStore.Load(const AName: string): TProfile;
begin
  var LPath := TPath.Combine(ProfileDir, AName + '.json');
  if not TFile.Exists(LPath) then
  begin
    raise EProfileLoadError.CreateFmt('프로파일 파일이 없습니다: %s', [LPath]);
  end;

  var LRoot := TJSONObject.ParseJSONValue(TFile.ReadAllText(LPath, TEncoding.UTF8)) as TJSONObject;
  if not Assigned(LRoot) then
  begin
    raise EProfileLoadError.CreateFmt('프로파일 JSON 파싱에 실패했습니다: %s', [LPath]);
  end;

  try
    Result := TProfile.Create;
    try
      Result.Name := LRoot.GetValue<string>('name', AName);
      Result.LayoutID := LRoot.GetValue<string>('layout', '6key-1knob');

      var LLayers := LRoot.GetValue<TJSONObject>('layers', nil);
      if not Assigned(LLayers) then
      begin
        Exit;
      end;

      for var LLayerPair in LLayers do
      begin
        var LLayer := Byte(StrToIntDef(LLayerPair.JsonString.Value, 0));
        if (LLayer < 1) or (LLayer > MAX_LAYERS) then
        begin
          Continue;
        end;

        var LKeys := LLayerPair.JsonValue as TJSONObject;
        for var LKeyPair in LKeys do
        begin
          var LKeyNum := Byte(StrToIntDef(LKeyPair.JsonString.Value, 0));
          if LKeyNum = 0 then
          begin
            Continue;
          end;

          var LKeyObj := LKeyPair.JsonValue as TJSONObject;

          // SetBinding 으로 소유권이 넘어가기 전까지 LBinding 은 그냥 지역 객체다.
          // 그 사이에 캐스팅이 실패하면 고아가 되므로 자체 try 로 보호한다.
          var LBinding := TKeyBinding.Create;
          try
            LBinding.ActionType := ParseActionType(LKeyObj.GetValue<string>('type', 'keyboard'));

            var LSteps := LKeyObj.GetValue<TJSONArray>('steps', nil);
            if Assigned(LSteps) then
            begin
              for var LStepValue in LSteps do
              begin
                var LStepObj := LStepValue as TJSONObject;
                LBinding.AddStep(
                  Byte(LStepObj.GetValue<Integer>('mods', 0)),
                  Byte(LStepObj.GetValue<Integer>('code', 0)));
              end;
            end;
          except
            LBinding.Free;
            raise;
          end;

          Result.SetBinding(LLayer, LKeyNum, LBinding);
        end;
      end;
    except
      // Load 를 빠져나가는 예외는 항상 EProfileLoadError 하나여야 한다. 호출자(UI)가
      // 그 타입만 잡아서 깨진 프로파일을 목록에서 빼도록 설계돼 있기 때문이다.
      // 하드 캐스팅은 EInvalidCast 를 던지므로 여기서 변환한다.
      on E: EProfileLoadError do
      begin
        Result.Free;
        raise;
      end;
      on E: Exception do
      begin
        Result.Free;
        raise EProfileLoadError.CreateFmt('프로파일 구조가 올바르지 않습니다: %s (%s: %s)',
          [LPath, E.ClassName, E.Message]);
      end;
    end;
  finally
    LRoot.Free;
  end;
end;

class function TProfileStore.ProfileDir: string;
begin
  var LAppData := TPath.GetHomePath;
  Result := TPath.Combine(TPath.Combine(LAppData, 'HIDKeyboard'), 'profiles');

  if not TDirectory.Exists(Result) then
  begin
    TDirectory.CreateDirectory(Result);
  end;
end;

class procedure TProfileStore.Save(const AProfile: TProfile);
begin
  var LRoot := TJSONObject.Create;
  try
    LRoot.AddPair('name', AProfile.Name);
    LRoot.AddPair('layout', AProfile.LayoutID);

    var LLayers := TJSONObject.Create;
    LRoot.AddPair('layers', LLayers);

    for var LLayer: Byte := 1 to MAX_LAYERS do
    begin
      var LKeys := TJSONObject.Create;
      var LHasAny := False;

      for var LKeyNum: Byte := 1 to 18 do
      begin
        var LBinding := AProfile.Binding[LLayer, LKeyNum];
        if not Assigned(LBinding) or (Length(LBinding.Steps) = 0) then
        begin
          Continue;
        end;

        LHasAny := True;

        var LKeyObj := TJSONObject.Create;
        LKeyObj.AddPair('type', TYPE_NAMES[LBinding.ActionType]);

        var LStepArray := TJSONArray.Create;
        for var LStep in LBinding.Steps do
        begin
          var LStepObj := TJSONObject.Create;
          LStepObj.AddPair('mods', TJSONNumber.Create(LStep.Mods));
          LStepObj.AddPair('code', TJSONNumber.Create(LStep.Code));
          LStepArray.AddElement(LStepObj);
        end;

        LKeyObj.AddPair('steps', LStepArray);
        LKeys.AddPair(LKeyNum.ToString, LKeyObj);
      end;

      if LHasAny then
      begin
        LLayers.AddPair(LLayer.ToString, LKeys);
      end
      else
      begin
        LKeys.Free;
      end;
    end;

    var LPath := TPath.Combine(ProfileDir, AProfile.Name + '.json');
    TFile.WriteAllText(LPath, LRoot.Format(2), TEncoding.UTF8);
    TSCLog.Instance.Info('프로파일 저장: ' + LPath, 'PROFILE');
  finally
    LRoot.Free;
  end;
end;
{$ENDREGION}

end.
```

- [ ] **Step 2: 컴파일 및 왕복 확인**

`Main.pas` 에 임시 버튼을 하나 붙여 다음을 확인한다.

1. 하드코딩 바인딩을 담은 프로파일을 `TProfileStore.Save` 로 저장
2. `%USERPROFILE%\HIDKeyboard\profiles\*.json` 을 열어 스펙 5절 형식과 일치하는지 눈으로 확인
3. `TProfileStore.Load` 로 다시 읽어 `BuildAll` 결과가 저장 전과 동일한지 로그로 비교

Expected: 저장 전후의 패킷 로그가 완전히 일치한다.

- [ ] **Step 3: 커밋**

```bash
git add -A
git commit -m "feat: 프로파일 JSON 입출력

프로파일 하나를 파일 하나로 저장한다. 키코드는 표시 이름이 아니라
숫자로 저장해 UI 변경이 파일 호환성을 깨뜨리지 않게 했다."
```

---

### Task 5: 메인 UI — 키패드 시각화와 편집 패널

**Files:**
- Modify: `src\Main.pas`, `src\Main.dfm` (전면 재구성)

**Interfaces:**
- Consumes: 앞선 모든 태스크의 공개 API
- Produces (모두 `TfrmMain` 의 private 멤버. 이후 태스크가 이 이름 그대로 호출한다):
  - 필드: `FProfile: TProfile`, `FSelectedKeyNum: Byte`, `FCurrentLayer: Byte`, `FDirty: Boolean`, `FKeyButtons: TDictionary<Byte, TSpeedButton>`
  - `procedure BuildKeypad` — 키 버튼을 다시 만든다 (배치 변경·DPI 변경 시)
  - `procedure RefreshKeypad` — 버튼 캡션만 현재 레이어 기준으로 갱신한다
  - `procedure RefreshEditor` — 우측 편집 패널을 선택된 키 기준으로 갱신한다
  - `procedure RefreshProfileList` — 좌측 프로파일 목록을 다시 채운다
  - `procedure MarkDirty` — 저장하지 않은 변경 표시를 켠다
  - `function  EntriesOf(AType: TKeyActionType): TArray<TKeyCodeEntry>`
  - `function  CaptionOfKey(AKeyNum: Byte): string`
  - `function  AskProfileName(const ACaption: string; const ADefault: string; out AName: string): Boolean`

- [ ] **Step 1: `Main.dfm` 재구성**

스펙 6절 화면 구성에 맞춰 배치한다.

- 좌측 `pnlProfiles: TPanel` — `lstProfiles: TListBox`, 버튼 4개(`btnNewProfile`, `btnCloneProfile`, `btnDeleteProfile`, `btnRenameProfile`)
- 중앙 상단 `pgLayers: TTabControl` — 탭 3개 ("레이어 1" ~ "레이어 3")
- 중앙 `pnlKeypad: TPanel` — 키 버튼은 코드에서 동적 생성
- 중앙 하단 `pnlDevice: TPanel` — `lblStatus`, `chkDryRun`, `btnApply`, `btnFlash`
- 우측 `pnlEditor: TPanel` — `lblSelected`, `rgActionType: TRadioGroup`, `lstSteps: TListBox`, `btnCapture`, `btnRemoveStep`, `lstCodes: TListBox`
- 하단 `pnlLog: TPanel` — `memoLog`, 접기 버튼

`TSplitter` 로 좌/중/우를 나눈다. 폼 `Scaled := True`.

- [ ] **Step 2: 키패드 버튼 동적 생성**

`Parent` 를 가장 먼저 설정한다 (CLAUDE.md 규칙 — 핸들이 필요한 호출은 그 이후).

```pascal
procedure TfrmMain.BuildKeypad;
const
  BTN_W = 64;   // 96DPI 기준 논리값
  BTN_H = 48;
  GAP = 6;
begin
  for var I := pnlKeypad.ControlCount - 1 downto 0 do
  begin
    pnlKeypad.Controls[I].Free;
  end;

  FKeyButtons.Clear;

  for var LSlot in TMiniKBLayout.SlotsOf(FProfile.LayoutID) do
  begin
    var LButton := TSpeedButton.Create(Self);
    LButton.Parent := pnlKeypad;          // Parent 먼저
    LButton.GroupIndex := 1;
    LButton.Tag := LSlot.KeyNum;
    LButton.Caption := LSlot.Caption;
    LButton.OnClick := KeyButtonClick;
    LButton.SetBounds(
      MulDiv(GAP + LSlot.Col * (BTN_W + GAP), CurrentPPI, 96),
      MulDiv(GAP + LSlot.Row * (BTN_H + GAP), CurrentPPI, 96),
      MulDiv(BTN_W, CurrentPPI, 96),
      MulDiv(BTN_H, CurrentPPI, 96));

    FKeyButtons.Add(LSlot.KeyNum, LButton);
  end;

  RefreshKeypad;
end;
```

`CurrentPPI` 는 `TControl` 의 public 프로퍼티다. protected 필드 `FCurrentPPI` 를 직접 참조하지 않는다.

`FKeyButtons` 는 `TDictionary<Byte, TSpeedButton>` 이다. 버튼의 소유권은 `Owner` 인 폼에 있으므로 `TObjectDictionary` 를 쓰지 않는다 — 두 곳에서 해제하면 이중 해제가 된다.

- [ ] **Step 3: `RefreshKeypad` 와 헬퍼 구현**

```pascal
procedure TfrmMain.RefreshKeypad;
begin
  for var LPair in FKeyButtons do
  begin
    var LCaption := CaptionOfKey(LPair.Key);
    var LBinding := FProfile.Binding[FCurrentLayer, LPair.Key];

    if Assigned(LBinding) and (Length(LBinding.Steps) > 0) then
    begin
      LCaption := LCaption + sLineBreak
        + TKeyCodes.ModsToString(LBinding.Steps[0].Mods)
        + TKeyCodes.NameOf(EntriesOf(LBinding.ActionType), LBinding.Steps[0].Code);

      if Length(LBinding.Steps) > 1 then
      begin
        LCaption := LCaption + Format(' (+%d)', [Length(LBinding.Steps) - 1]);
      end;
    end;

    LPair.Value.Caption := LCaption;
  end;
end;

function TfrmMain.CaptionOfKey(AKeyNum: Byte): string;
begin
  for var LSlot in TMiniKBLayout.SlotsOf(FProfile.LayoutID) do
  begin
    if LSlot.KeyNum = AKeyNum then
    begin
      Exit(LSlot.Caption);
    end;
  end;

  Result := Format('KEY%d', [AKeyNum]);
end;

function TfrmMain.EntriesOf(AType: TKeyActionType): TArray<TKeyCodeEntry>;
begin
  case AType of
    katMedia:
      Result := TKeyCodes.MediaEntries;
    katMouse:
      Result := TKeyCodes.MouseEntries;
  else
    Result := TKeyCodes.KeyboardEntries;
  end;
end;

procedure TfrmMain.MarkDirty;
begin
  FDirty := True;
  btnFlash.Enabled := False;
  Caption := Format('HIDKeyboard — %s *', [FProfile.Name]);

  // 편집 내용은 즉시 파일에 저장한다. 별도의 저장 버튼을 두지 않는다.
  TProfileStore.Save(FProfile);
end;
```

**저장 정책을 여기서 확정한다.** 프로파일 파일 저장은 편집 즉시 자동으로 이루어지고, 사용자가 누를 저장 버튼은 없다. 제목 표시줄의 `*` 는 "파일에 저장되지 않음"이 아니라 **"장치에 아직 반영되지 않음"** 을 뜻한다. 파일과 장치는 별개의 목적지이며, 이 앱에서 명시적 조작이 필요한 쪽은 장치뿐이다.

`MarkDirty` 가 `btnFlash` 를 잠그는 이유도 같은 맥락이다. 편집한 내용은 아직 장치에 올라가지 않았으므로, 그 상태에서 플래시에 구우면 **이전에 적용된 내용**이 구워진다. `btnApply` 성공 시에만 `btnFlash` 가 열린다.

- [ ] **Step 4: 선택과 편집 패널 연동**

```pascal
procedure TfrmMain.KeyButtonClick(Sender: TObject);
begin
  FSelectedKeyNum := Byte(TComponent(Sender).Tag);
  RefreshEditor;
end;

procedure TfrmMain.RefreshEditor;
begin
  var LBinding := FProfile.Binding[FCurrentLayer, FSelectedKeyNum];

  lblSelected.Caption := Format('선택: %s', [CaptionOfKey(FSelectedKeyNum)]);
  lstSteps.Items.BeginUpdate;
  try
    lstSteps.Items.Clear;

    if not Assigned(LBinding) then
    begin
      rgActionType.ItemIndex := 0;
      Exit;
    end;

    rgActionType.ItemIndex := Ord(LBinding.ActionType);

    for var I := 0 to High(LBinding.Steps) do
    begin
      lstSteps.Items.Add(Format('%d  %s%s', [
        I + 1,
        TKeyCodes.ModsToString(LBinding.Steps[I].Mods),
        TKeyCodes.NameOf(EntriesOf(LBinding.ActionType), LBinding.Steps[I].Code)]));
    end;
  finally
    lstSteps.Items.EndUpdate;
  end;
end;
```

`EntriesOf(AType: TKeyActionType): TArray<TKeyCodeEntry>` 는 타입에 따라 `TKeyCodes.KeyboardEntries` / `MediaEntries` / `MouseEntries` 를 돌려주는 private 헬퍼다. `CaptionOfKey(AKeyNum: Byte): string` 은 `TMiniKBLayout.SlotsOf` 에서 캡션을 찾는 private 헬퍼다.

- [ ] **Step 5: 프로파일 목록 연동**

`lstProfiles` 를 `TProfileStore.List` 로 채우고, 선택이 바뀌면 `TProfileStore.Load` 로 교체한다. 로드 실패 시 그 항목만 목록에서 빼고 나머지는 유지한다.

```pascal
procedure TfrmMain.RefreshProfileList;
begin
  lstProfiles.Items.BeginUpdate;
  try
    lstProfiles.Items.Clear;

    for var LName in TProfileStore.List do
    begin
      lstProfiles.Items.Add(LName);
    end;
  finally
    lstProfiles.Items.EndUpdate;
  end;
end;

procedure TfrmMain.lstProfilesClick(Sender: TObject);
begin
  if lstProfiles.ItemIndex < 0 then
  begin
    Exit;
  end;

  var LName := lstProfiles.Items[lstProfiles.ItemIndex];

  try
    var LLoaded := TProfileStore.Load(LName);
    FreeAndNil(FProfile);
    FProfile := LLoaded;
  except
    on E: EProfileLoadError do
    begin
      TSCLog.Instance.Error(Format('프로파일 로드 실패: %s (%s)', [LName, E.Message]), 'PROFILE');
      Log(Format('"%s" 을(를) 읽을 수 없어 목록에서 제외합니다', [LName]));
      lstProfiles.Items.Delete(lstProfiles.ItemIndex);
      Exit;
    end;
  end;

  BuildKeypad;
  RefreshEditor;
end;
```

- [ ] **Step 6: 프로파일 신규·복제·삭제·이름변경 구현**

이름은 파일명이 되므로 검증이 필요하다. 빈 문자열, 중복, `TPath.GetInvalidFileNameChars` 에 포함된 문자를 막는다.

```pascal
function TfrmMain.AskProfileName(const ACaption: string; const ADefault: string;
  out AName: string): Boolean;
begin
  Result := False;
  AName := InputBox(ACaption, '프로파일 이름', ADefault).Trim;

  if AName.IsEmpty then
  begin
    Exit;
  end;

  for var LChar in TPath.GetInvalidFileNameChars do
  begin
    if AName.Contains(LChar) then
    begin
      MessageDlg(Format('이름에 사용할 수 없는 문자가 있습니다: %s', [LChar]),
        mtWarning, [mbOK], 0);
      Exit;
    end;
  end;

  if TProfileStore.Exists(AName) then
  begin
    MessageDlg(Format('"%s" 은(는) 이미 있습니다', [AName]), mtWarning, [mbOK], 0);
    Exit;
  end;

  Result := True;
end;

procedure TfrmMain.btnNewProfileClick(Sender: TObject);
begin
  var LName := '';
  if not AskProfileName('새 프로파일', '새 프로파일', LName) then
  begin
    Exit;
  end;

  var LProfile := TProfile.Create;
  LProfile.Name := LName;
  TProfileStore.Save(LProfile);
  LProfile.Free;

  RefreshProfileList;
  lstProfiles.ItemIndex := lstProfiles.Items.IndexOf(LName);
  lstProfilesClick(nil);
end;

procedure TfrmMain.btnCloneProfileClick(Sender: TObject);
begin
  if lstProfiles.ItemIndex < 0 then
  begin
    Exit;
  end;

  var LName := '';
  if not AskProfileName('프로파일 복제', FProfile.Name + ' 사본', LName) then
  begin
    Exit;
  end;

  var LOldName := FProfile.Name;
  FProfile.Name := LName;
  TProfileStore.Save(FProfile);
  FProfile.Name := LOldName;

  RefreshProfileList;
end;

procedure TfrmMain.btnDeleteProfileClick(Sender: TObject);
begin
  if lstProfiles.ItemIndex < 0 then
  begin
    Exit;
  end;

  var LName := lstProfiles.Items[lstProfiles.ItemIndex];

  if MessageDlg(Format('"%s" 을(를) 삭제할까요?', [LName]),
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
  begin
    Exit;
  end;

  TProfileStore.Delete(LName);
  RefreshProfileList;
end;

procedure TfrmMain.btnRenameProfileClick(Sender: TObject);
begin
  if lstProfiles.ItemIndex < 0 then
  begin
    Exit;
  end;

  var LOldName := FProfile.Name;
  var LName := '';
  if not AskProfileName('이름 변경', LOldName, LName) then
  begin
    Exit;
  end;

  FProfile.Name := LName;
  TProfileStore.Save(FProfile);
  TProfileStore.Delete(LOldName);

  RefreshProfileList;
  lstProfiles.ItemIndex := lstProfiles.Items.IndexOf(LName);
end;
```

`AskProfileName` 도 `TfrmMain` 의 private 멤버다. `implementation` 쪽 `uses` 에 `System.IOUtils`, `Vcl.Dialogs` 를 추가한다.

**첫 실행 시 프로파일이 하나도 없으면** `FormCreate` 에서 "기본" 프로파일을 만들어 저장하고 선택한다. 빈 목록으로 시작하면 편집할 대상이 없어 아무것도 할 수 없다.

- [ ] **Step 7: 컴파일 및 육안 확인**

Expected: 프로파일 목록·키패드·편집 패널이 모두 표시되고, 키를 클릭하면 편집 패널의 선택 표시가 바뀐다. 프로파일을 만들고 지우면 `%USERPROFILE%\HIDKeyboard\profiles\` 의 파일이 따라 바뀐다.

- [ ] **Step 8: 커밋**

```bash
git add -A
git commit -m "feat: 메인 UI 구성

실물 배치를 그대로 그린 키패드, 프로파일 목록, 편집 패널을 붙였다.
노브는 좌회전/누르기/우회전 세 슬롯으로 일반 키와 같은 편집 UI를 쓴다."
```

---

### Task 6: 키 조합 캡처

**Files:**
- Create: `src\MiniKB.Capture.pas`
- Modify: `src\Main.pas`, `HIDKeyboard.dpr`

**Interfaces:**
- Consumes: `TKeyCodes.VKeyToUsage`, `MOD_*` (Task 2)
- Produces:
  - `TCaptureResult = record Mods: Byte; Code: Byte; end`
  - `TKeyCapture.Start(const AOnCaptured: TProc<TCaptureResult>)`
  - `TKeyCapture.Stop`
  - `TKeyCapture.IsCapturing: Boolean`

- [ ] **Step 1: `MiniKB.Capture.pas` 작성**

로우레벨 훅은 프로세스당 하나만 관리하면 되므로 클래스 메서드로 둔다. 훅 콜백은 전역 함수여야 한다.

```pascal
unit MiniKB.Capture;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>캡처된 키 조합.</summary>
  TCaptureResult = record
    Mods: Byte;
    Code: Byte;
  end;

  /// <summary>로우레벨 훅으로 키 조합 하나를 가로채 알려준다.</summary>
  TKeyCapture = class
  public
    /// <summary>캡처를 시작한다. 다음에 눌리는 조합 하나를 잡고 자동으로 중단한다.</summary>
    /// <param name="AOnCaptured">캡처 완료 시 호출될 콜백. 메인 스레드에서 호출된다</param>
    /// <exception cref="EHIDKeyboardError">훅 설치에 실패한 경우 발생</exception>
    class procedure Start(const AOnCaptured: TProc<TCaptureResult>); static;
    /// <summary>캡처를 중단하고 훅을 해제한다. 캡처 중이 아니면 아무 동작도 하지 않는다.</summary>
    class procedure Stop; static;
    /// <summary>현재 캡처 중인지 여부.</summary>
    class function IsCapturing: Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  MiniKB.Types,
  MiniKB.KeyCodes;
{$ENDREGION}

var
  GHook: HHOOK = 0;
  GCallback: TProc<TCaptureResult> = nil;

function IsModifierKey(AVirtualKey: DWORD): Boolean;
begin
  Result := AVirtualKey in [VK_LCONTROL, VK_RCONTROL, VK_CONTROL,
    VK_LSHIFT, VK_RSHIFT, VK_SHIFT,
    VK_LMENU, VK_RMENU, VK_MENU,
    VK_LWIN, VK_RWIN];
end;

function CurrentMods: Byte;
begin
  Result := 0;

  if (GetAsyncKeyState(VK_CONTROL) and $8000) <> 0 then
  begin
    Result := Result or MOD_CTRL;
  end;

  if (GetAsyncKeyState(VK_SHIFT) and $8000) <> 0 then
  begin
    Result := Result or MOD_SHIFT;
  end;

  if (GetAsyncKeyState(VK_MENU) and $8000) <> 0 then
  begin
    Result := Result or MOD_ALT;
  end;

  if ((GetAsyncKeyState(VK_LWIN) and $8000) <> 0)
    or ((GetAsyncKeyState(VK_RWIN) and $8000) <> 0) then
  begin
    Result := Result or MOD_WIN;
  end;
end;

function LowLevelKeyboardProc(ACode: Integer; AWParam: WPARAM;
  ALParam: LPARAM): LRESULT; stdcall;
begin
  if ACode <> HC_ACTION then
  begin
    Exit(CallNextHookEx(GHook, ACode, AWParam, ALParam));
  end;

  if (AWParam <> WM_KEYDOWN) and (AWParam <> WM_SYSKEYDOWN) then
  begin
    Exit(CallNextHookEx(GHook, ACode, AWParam, ALParam));
  end;

  var LInfo := PKBDLLHOOKSTRUCT(ALParam)^;

  // modifier 만 눌린 상태에서는 계속 기다린다
  if IsModifierKey(LInfo.vkCode) then
  begin
    Exit(1);
  end;

  var LUsage := TKeyCodes.VKeyToUsage(Word(LInfo.vkCode));
  if LUsage = 0 then
  begin
    // 매핑할 수 없는 키는 무시하되 다른 앱으로 새어 나가지 않게 막는다
    Exit(1);
  end;

  var LResult: TCaptureResult;
  LResult.Mods := CurrentMods;
  LResult.Code := LUsage;

  var LCallback := GCallback;
  TKeyCapture.Stop;

  if Assigned(LCallback) then
  begin
    LCallback(LResult);
  end;

  Result := 1;
end;

{$REGION 'TKeyCapture'}
class function TKeyCapture.IsCapturing: Boolean;
begin
  Result := GHook <> 0;
end;

class procedure TKeyCapture.Start(const AOnCaptured: TProc<TCaptureResult>);
begin
  Stop;

  GCallback := AOnCaptured;
  GHook := SetWindowsHookEx(WH_KEYBOARD_LL, @LowLevelKeyboardProc, HInstance, 0);

  if GHook = 0 then
  begin
    GCallback := nil;
    raise EHIDKeyboardError.CreateFmt('키보드 훅 설치에 실패했습니다 (오류 %d)', [GetLastError]);
  end;
end;

class procedure TKeyCapture.Stop;
begin
  if GHook <> 0 then
  begin
    UnhookWindowsHookEx(GHook);
    GHook := 0;
  end;

  GCallback := nil;
end;
{$ENDREGION}

initialization

finalization
  TKeyCapture.Stop;

end.
```

- [ ] **Step 2: `Main.pas` 에 캡처 버튼 연결**

`GCallback` 은 anonymous method 라 캡처하는 변수는 `var` 블록에 두어야 한다 (CLAUDE.md 클로저 예외).

```pascal
procedure TfrmMain.btnCaptureClick(Sender: TObject);
var
  LLayer: Byte;
  LKeyNum: Byte;
begin
  if FSelectedKeyNum = 0 then
  begin
    Exit;
  end;

  LLayer := FCurrentLayer;
  LKeyNum := FSelectedKeyNum;

  btnCapture.Caption := '조합을 누르세요…';
  btnCapture.Enabled := False;

  // Start 가 실패하면(SetWindowsHookEx 실패) 예외가 나가면서 버튼이 비활성인 채로
  // 영구히 남는다. try/except 로 그 경우 버튼을 되돌린다.
  try
    TKeyCapture.Start(
      procedure(AResult: TCaptureResult)
      begin
        var LBinding := FProfile.Binding[LLayer, LKeyNum];
        if not Assigned(LBinding) then
        begin
          LBinding := TKeyBinding.Create;
          LBinding.ActionType := katKeyboard;
          FProfile.SetBinding(LLayer, LKeyNum, LBinding);
        end;

        LBinding.AddStep(AResult.Mods, AResult.Code);

        btnCapture.Caption := '키 녹음';
        btnCapture.Enabled := True;
        RefreshEditor;
        MarkDirty;
      end);
  except
    on E: Exception do
    begin
      btnCapture.Caption := '키 녹음';
      btnCapture.Enabled := True;
      TSCLog.Instance.Error(Format('키 캡처 시작 실패: %s: %s',
        [E.ClassName, E.Message]), 'UI');
      Log('키 녹음을 시작할 수 없습니다 — ' + E.Message);
    end;
  end;
end;
```

`MarkDirty` 는 저장하지 않은 변경 표시를 켜고 `btnFlash.Enabled := False` 로 되돌리는 private 메서드다.

폼 `OnClose` 에서 `TKeyCapture.Stop` 을 호출해 훅이 남지 않게 한다.

- [ ] **Step 3: 컴파일 및 동작 확인**

Expected: `[키 녹음]` 을 누른 뒤 `Ctrl+Shift+S` 를 누르면 단계 목록에 "1 Ctrl+Shift+S" 가 추가되고, **그 조합이 다른 창으로 전달되지 않는다.**

- [ ] **Step 4: 커밋**

```bash
git add -A
git commit -m "feat: 로우레벨 훅 기반 키 조합 캡처

캡처 중에는 잡은 조합이 다른 앱으로 전달되지 않게 막는다.
폼 종료와 유닛 finalization 에서 훅을 반드시 해제한다."
```

---

### Task 7: 멀티미디어와 마우스 타입

**Files:**
- Modify: `src\MiniKB.KeyCodes.pas` (실측값 반영)
- Modify: `src\MiniKB.Protocol.pas` (필요 시 ReportID 분기)
- Modify: `src\Main.pas`

**Interfaces:**
- Consumes: 앞선 태스크 전부
- Produces: 없음 (기존 API에 타입 분기 추가)

- [ ] **Step 1: 편집 패널 타입 전환 구현**

`rgActionType.OnClick` 에서 선택된 타입에 따라 `lstCodes` 를 채우고, 키보드 타입일 때만 `btnCapture` 를 활성화한다.

```pascal
procedure TfrmMain.rgActionTypeClick(Sender: TObject);
begin
  var LType := TKeyActionType(rgActionType.ItemIndex);

  btnCapture.Enabled := LType = katKeyboard;

  lstCodes.Items.BeginUpdate;
  try
    lstCodes.Items.Clear;

    for var LEntry in EntriesOf(LType) do
    begin
      lstCodes.Items.AddObject(LEntry.Name, TObject(NativeInt(LEntry.Code)));
    end;
  finally
    lstCodes.Items.EndUpdate;
  end;

  var LBinding := FProfile.Binding[FCurrentLayer, FSelectedKeyNum];
  if Assigned(LBinding) and (LBinding.ActionType <> LType) then
  begin
    // 타입이 바뀌면 기존 단계는 의미가 없다
    LBinding.ClearSteps;
    LBinding.ActionType := LType;
    RefreshEditor;
    MarkDirty;
  end;
end;

procedure TfrmMain.lstCodesDblClick(Sender: TObject);
begin
  if lstCodes.ItemIndex < 0 then
  begin
    Exit;
  end;

  var LCode := Byte(NativeInt(lstCodes.Items.Objects[lstCodes.ItemIndex]));

  var LBinding := FProfile.Binding[FCurrentLayer, FSelectedKeyNum];
  if not Assigned(LBinding) then
  begin
    LBinding := TKeyBinding.Create;
    LBinding.ActionType := TKeyActionType(rgActionType.ItemIndex);
    FProfile.SetBinding(FCurrentLayer, FSelectedKeyNum, LBinding);
  end;

  LBinding.AddStep(0, LCode);
  RefreshEditor;
  MarkDirty;
end;
```

- [ ] **Step 2: 실장치로 멀티미디어 코드 확정**

Task 1 Step 7 에서 확정한 ReportID 에 따라 인코딩이 갈린다 (스펙 2.5).

노브 좌/우(키 13/15)에 볼륨 감소/증가를 매핑해 굽고 실제로 볼륨이 조절되는지 확인한다. 동작하지 않으면 `MediaEntries` 의 코드값을 조정한다.

ReportID 가 `0` 으로 확정된 경우, `BuildKey` 에서 멀티미디어 타입의 코드를 `Data[5]` 가 아니라 `Data[4]` 에 넣어야 할 수 있다 — 원본 앱 IL의 `MULKey.KEY_Play_Click` 이 ReportID 0 에서 `buff[KEY_Char_Num]` 에, 2 이상에서 `buff[KEY_Char_Num + 1]` 에 쓰기 때문이다. 실측 결과에 따라 `BuildKey` 에 다음 분기를 추가한다.

```pascal
// ReportID 0 세대에서 멀티미디어 코드 위치가 한 칸 앞인 경우에만 사용한다
if (ABinding.ActionType = katMedia) and (AReportIDGeneration = 0) then
begin
  LPacket.Data[4] := ABinding.Steps[I].Code;
  LPacket.Data[5] := 0;
end;
```

이 분기가 필요하면 `BuildKey` 와 `BuildAll` 에 `AReportIDGeneration: Byte` 파라미터를 추가하고, 호출부에서 `FDevice.ReportID` 를 넘긴다. **필요하지 않으면 추가하지 않는다** — 실측으로 판단한다.

- [ ] **Step 3: 마우스 동작 확인**

키 하나에 "휠 위로"를 매핑해 굽고 실제로 스크롤되는지 확인한다. 동작하지 않으면 `MouseEntries` 코드값을 조정한다.

- [ ] **Step 4: 확정된 값을 스펙에 기록**

멀티미디어·마우스 코드표를 스펙 문서 2.5절에 표로 추가한다.

- [ ] **Step 5: 커밋**

```bash
git add -A
git commit -m "feat: 멀티미디어와 마우스 타입 지원

실측으로 확정한 코드표를 반영하고 편집 패널의 타입 전환을 붙였다."
```

---

### Task 8: 레이어와 매크로 다단계

**Files:**
- Modify: `src\Main.pas`, `src\Main.dfm`

- [ ] **Step 1: 레이어 탭 연동**

```pascal
procedure TfrmMain.pgLayersChange(Sender: TObject);
begin
  FCurrentLayer := Byte(pgLayers.TabIndex + 1);
  RefreshKeypad;
  RefreshEditor;
end;
```

`RefreshKeypad` 는 각 키 버튼의 캡션에 현재 레이어의 바인딩 요약을 덧붙인다 (예: `KEY1\nCtrl+Shift+S`). 바인딩이 없으면 캡션만 표시한다.

- [ ] **Step 2: 단계 제거와 순서 확인**

`btnRemoveStep` 으로 `lstSteps` 에서 선택한 단계를 제거한다.

```pascal
procedure TfrmMain.btnRemoveStepClick(Sender: TObject);
begin
  if lstSteps.ItemIndex < 0 then
  begin
    Exit;
  end;

  var LBinding := FProfile.Binding[FCurrentLayer, FSelectedKeyNum];
  if not Assigned(LBinding) then
  begin
    Exit;
  end;

  LBinding.RemoveStep(lstSteps.ItemIndex);
  RefreshEditor;
  MarkDirty;
end;
```

단계가 `MAX_KEY_STEPS` 에 도달하면 `btnCapture` 와 `lstCodes` 를 비활성화하고 "최대 6단계" 안내를 표시한다.

- [ ] **Step 3: 실장치로 레이어와 매크로 확인**

레이어 1과 2에 서로 다른 값을 매핑해 굽고, 레이어 전환이 실제로 동작하는지 확인한다. **장치의 레이어 전환 트리거가 무엇인지 확인해 기록한다** — 원본 앱 IL에는 호스트에서 `0xA1` 로 전환하는 경로만 있고 장치 자체의 전환 조작은 드러나지 않는다. 하드웨어 조합키가 있는지 확인한다.

키 하나에 2단계 매크로(예: `Ctrl+C` → `Ctrl+V`)를 넣고 실제로 두 동작이 순서대로 나오는지 확인한다.

- [ ] **Step 4: 커밋**

```bash
git add -A
git commit -m "feat: 레이어 전환과 매크로 다단계 편집"
```

---

### Task 9: LED 설정 다이얼로그

**Files:**
- Create: `src\LEDConfig.pas`, `src\LEDConfig.dfm`
- Modify: `src\Main.pas` (메뉴 항목), `HIDKeyboard.dpr`

- [ ] **Step 1: `LEDConfig.pas` / `.dfm` 작성**

LED는 키 번호가 아니라 `0xB0` 전역 커맨드다 (스펙 2.6). 다이얼로그는 모드 선택 라디오와 적용 버튼만 갖는다.

패킷 형식은 원본 앱 IL 기준으로 `Data[0] = $B0`, `Data[1] = (레이어 shl 4) or 8`, `Data[2] = 모드번호` 다. 모드 개수와 각 모드의 의미는 Step 2 에서 실장치로 확인한다.

`LEDConfig.dfm` 에는 `rgMode: TRadioGroup`, `btnApplyLED: TButton`, `btnClose: TButton` 을 둔다. `rgMode.Items` 는 우선 "모드 0" ~ "모드 7" 로 채우고 Step 2 결과로 이름을 고친다.

```pascal
unit LEDConfig;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  Vcl.ExtCtrls,
  MiniKB.HID;
{$ENDREGION}

type
  /// <summary>LED 모드를 선택해 장치에 전송하는 다이얼로그.</summary>
  TfrmLEDConfig = class(TForm)
    rgMode: TRadioGroup;
    btnApplyLED: TButton;
    btnClose: TButton;
    procedure btnApplyLEDClick(Sender: TObject);
  private
    FDevice: TMiniKBDevice;
    FLayer: Byte;
  public
    /// <summary>다이얼로그를 모달로 띄운다.</summary>
    /// <param name="ADevice">전송에 사용할 장치. 연결되어 있어야 한다</param>
    /// <param name="ALayer">LED 모드를 적용할 레이어</param>
    class procedure Execute(ADevice: TMiniKBDevice; ALayer: Byte); static;
  end;

implementation

{$R *.dfm}

{$REGION 'uses'}
uses
  MiniKB.Types,
  MiniKB.Protocol,
  SCLog;
{$ENDREGION}

{$REGION 'TfrmLEDConfig'}
procedure TfrmLEDConfig.btnApplyLEDClick(Sender: TObject);
begin
  if not FDevice.IsConnected then
  begin
    Exit;
  end;

  var LPacket := TMiniKBProtocol.BuildLEDMode(FLayer, Byte(rgMode.ItemIndex));

  if FDevice.WritePacket(LPacket) then
  begin
    FDevice.WritePacket(TMiniKBProtocol.BuildFlashSave);
    TSCLog.Instance.Info(Format('LED 모드 %d 적용', [rgMode.ItemIndex]), 'HID');
  end;
end;

class procedure TfrmLEDConfig.Execute(ADevice: TMiniKBDevice; ALayer: Byte);
begin
  var LForm := TfrmLEDConfig.Create(nil);
  try
    LForm.FDevice := ADevice;
    LForm.FLayer := ALayer;
    LForm.ShowModal;
  finally
    LForm.Free;
  end;
end;
{$ENDREGION}

end.
```

`Main.pas` 에 `TMainMenu` 항목("도구 > LED 설정")을 추가하고 `TfrmLEDConfig.Execute(FDevice, FCurrentLayer)` 를 호출한다. 장치 미연결 시 메뉴 항목을 비활성화한다.

`MiniKB.Protocol` 에 다음을 추가한다.

```pascal
/// <summary>LED 모드 설정 패킷(0xB0)을 만든다.</summary>
/// <param name="ALayer">적용할 레이어</param>
/// <param name="AMode">LED 모드 번호</param>
class function BuildLEDMode(ALayer: Byte; AMode: Byte): TKBPacket; static;
```

```pascal
class function TMiniKBProtocol.BuildLEDMode(ALayer: Byte; AMode: Byte): TKBPacket;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Data[0] := $B0;
  Result.Data[1] := (ALayer shl 4) or katLED.ToProtocolCode;
  Result.Data[2] := AMode;
end;
```

- [ ] **Step 2: 실장치로 모드 확인**

모드 번호를 0부터 하나씩 보내며 LED가 어떻게 바뀌는지 기록하고, 다이얼로그의 라디오 항목 이름에 반영한다.

- [ ] **Step 3: 커밋**

```bash
git add -A
git commit -m "feat: LED 모드 설정 다이얼로그"
```

---

### Task 10: 핫플러그, DPI 검증, 마감

**Files:**
- Modify: `src\Main.pas`, `src\Main.dfm`
- Create: `README.md`

- [ ] **Step 1: `WM_DEVICECHANGE` 처리**

```pascal
procedure TfrmMain.WMDeviceChange(var AMessage: TMessage);
begin
  inherited;

  if (AMessage.WParam = DBT_DEVICEARRIVAL)
    or (AMessage.WParam = DBT_DEVICEREMOVECOMPLETE) then
  begin
    HandleDeviceChange;
  end;
end;
```

`HandleDeviceChange` 는 현재 연결 상태와 실제 상태가 다를 때만 재연결/해제하고 `UpdateDeviceStatus` 를 부른다. 재연결 시 ReportID 탐지가 다시 돌아간다.

메시지 선언은 폼 `private` 에 `procedure WMDeviceChange(var AMessage: TMessage); message WM_DEVICECHANGE;` 로 둔다.

- [ ] **Step 2: `ChangeScale` 오버라이드**

동적 생성 버튼의 위치·크기가 DPI 변경에 따라가도록 한다.

```pascal
procedure TfrmMain.ChangeScale(M: Integer; D: Integer; isDpiChange: Boolean);
begin
  inherited ChangeScale(M, D, isDpiChange);

  if isDpiChange then
  begin
    BuildKeypad;
  end;
end;
```

- [ ] **Step 3: DPI 검증**

Windows 디스플레이 배율을 100% / 150% / 200% 로 바꿔가며 확인한다. 모니터 간 이동도 확인한다.

Expected: 키패드 버튼·폰트·여백이 흐릿함이나 잘림 없이 스케일되고, 고정 픽셀로 남는 요소가 없다.

- [ ] **Step 4: `README.md` 작성**

빌드 방법(dcc64 명령), 장치 정보, 프로파일 파일 위치, 프로토콜 문서 링크를 적는다.

- [ ] **Step 5: 커밋**

```bash
git add -A
git commit -m "feat: 핫플러그 감지와 DPI 대응, README 추가"
```

---

## 실측 항목 추적

스펙 8절의 미확정 항목이 어느 태스크에서 확정되는지 정리한다. 각 항목은 확정 즉시 스펙 문서에 기록한다.

| 항목 | 확정 태스크 | 영향 |
|---|---|---|
| ReportID 실측값 | Task 1 Step 7 | 멀티미디어 인코딩 분기 |
| 물리 키 번호 대응 | Task 3 Step 4 | `MiniKB.Layout` 의 `Row`/`Col` |
| 노브 방향 | Task 3 Step 4 | `MiniKB.Layout` 의 캡션 |
| modifier 비트 배치 | Task 3 Step 4 | `MiniKB.KeyCodes` 의 `MOD_*` |
| 빈 키 패킷 동작 | Task 3 Step 4 | `BuildEmptyKey` |
| 멀티미디어 코드값 | Task 7 Step 2 | `MediaEntries`, `BuildKey` |
| 마우스 코드값 | Task 7 Step 3 | `MouseEntries` |
| LED 모드 번호 | Task 9 Step 2 | `LEDConfig` 라디오 항목 |
| 레이어 전환 트리거 | Task 8 Step 3 | 문서화만 |
