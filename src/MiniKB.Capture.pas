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

  var LInfo := PKBDLLHookStruct(ALParam)^;

  // modifier 만 눌린 상태에서는 계속 기다린다
  if IsModifierKey(LInfo.VKCode) then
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
