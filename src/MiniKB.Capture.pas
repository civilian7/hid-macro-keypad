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
    /// <summary>현재 캡처 중인지 여부.</summary>
    class function IsCapturing: Boolean; static;
    /// <summary>캡처를 시작한다. 다음에 눌리는 조합 하나를 잡고 자동으로 중단한다.</summary>
    /// <param name="AOnCaptured">캡처 완료 시 호출될 콜백. 메인 스레드에서 호출된다</param>
    /// <exception cref="EHIDKeyboardError">훅 설치에 실패한 경우 발생</exception>
    class procedure Start(const AOnCaptured: TProc<TCaptureResult>); static;
    /// <summary>캡처를 중단하고 훅을 해제한다. 캡처 중이 아니면 아무 동작도 하지 않는다.</summary>
    class procedure Stop; static;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Messages,
  Winapi.Windows,
  MiniKB.Types,
  MiniKB.KeyCodes;
{$ENDREGION}

type
  // WH_KEYBOARD_LL 훅 콜백에 전달되는 구조체 — RTL 에 선언이 없어 직접 정의한다
  TKBDLLHookStruct = record
    VKCode: DWORD;
    ScanCode: DWORD;
    Flags: DWORD;
    Time: DWORD;
    ExtraInfo: ULONG_PTR;
  end;
  PKBDLLHookStruct = ^TKBDLLHookStruct;

var
  GHook: HHOOK = 0;
  GCallback: TProc<TCaptureResult> = nil;
  GMods: Byte = 0;

function ModBitOf(AVirtualKey: DWORD): Byte;
begin
  case AVirtualKey of
    VK_LCONTROL, VK_RCONTROL, VK_CONTROL:
      Result := MOD_CTRL;
    VK_LSHIFT, VK_RSHIFT, VK_SHIFT:
      Result := MOD_SHIFT;
    VK_LMENU, VK_RMENU, VK_MENU:
      Result := MOD_ALT;
    VK_LWIN, VK_RWIN:
      Result := MOD_WIN;
  else
    Result := 0;
  end;
end;

function LowLevelKeyboardProc(ACode: Integer; AWParam: WPARAM;
  ALParam: LPARAM): LRESULT; stdcall;
begin
  if ACode <> HC_ACTION then
  begin
    Exit(CallNextHookEx(GHook, ACode, AWParam, ALParam));
  end;

  var LInfo := PKBDLLHookStruct(ALParam)^;
  var LIsDown := (AWParam = WM_KEYDOWN) or (AWParam = WM_SYSKEYDOWN);
  var LIsUp := (AWParam = WM_KEYUP) or (AWParam = WM_SYSKEYUP);

  // modifier 는 훅이 직접 추적한다. 키다운을 삼키면 Windows 의 키 상태 테이블이
  // 갱신되지 않아 GetAsyncKeyState 로는 조합을 읽을 수 없다 — 자기가 소비한 정보를
  // 시스템에 되묻는 셈이 된다.
  var LModBit := ModBitOf(LInfo.VKCode);
  if LModBit <> 0 then
  begin
    if LIsDown then
    begin
      GMods := GMods or LModBit;
    end
    else
    if LIsUp then
    begin
      GMods := GMods and not LModBit;
    end;

    Exit(1);
  end;

  // 일반 키의 키업도 삼킨다 — 캡처 중에는 어떤 키 이벤트도 새어나가지 않는다
  if not LIsDown then
  begin
    Exit(1);
  end;

  var LUsage := TKeyCodes.VKeyToUsage(Word(LInfo.VKCode));
  if LUsage = 0 then
  begin
    // 매핑할 수 없는 키는 무시하되 다른 앱으로 새어 나가지 않게 막는다
    Exit(1);
  end;

  var LResult: TCaptureResult;
  LResult.Mods := GMods;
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
  GMods := 0;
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
  GMods := 0;
end;
{$ENDREGION}

initialization

finalization
  TKeyCapture.Stop;

end.
