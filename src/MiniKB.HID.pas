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
    /// <summary>핸들을 열지 않고 장치가 시스템에 열거되는지만 확인한다.</summary>
    /// <remarks>이 앱은 DBT_DEVTYP_DEVICEINTERFACE 알림에 등록하지 않으므로(RegisterDeviceNotification
    /// 없음) WM_DEVICECHANGE 의 WParam 만으로는 우리 장치인지 알 수 없다 — 핫플러그 처리는
    /// 이 메서드로 실제 열거 상태를 직접 확인해 판단한다.</remarks>
    /// <returns>장치가 열거되면 True(연결 여부와 무관 — 이미 연결돼 있어도 True).</returns>
    function  IsDevicePresent: Boolean;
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
  FReportID := 0;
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

function TMiniKBDevice.IsDevicePresent: Boolean;
begin
  var LPath := '';
  Result := FindDevicePath(LPath);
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
