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

  /// <summary>마우스 동작 내부 식별자. `TKeyStep.Code` 에 저장되는 값이며, 장치가 받는
  /// 바이트와 다르다 — 버튼은 패킷 [2]에 비트 값을, 휠은 [5]에 부호값을 쓰는 등 동작마다
  /// 실제로 채워지는 패킷 자리가 다르기 때문이다. 4바이트 HID 마우스 리포트로 펼치는 변환은
  /// `MiniKB.Protocol.TMiniKBProtocol.BuildMouseKey` 가 담당한다. 근거는 설계 스펙 2.4.1 절.</summary>
  MOUSE_LEFT = 1;
  MOUSE_RIGHT = 2;
  MOUSE_MIDDLE = 3;
  MOUSE_WHEEL_UP = 4;
  MOUSE_WHEEL_DOWN = 5;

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
  // Consumer Page(0x0C) usage ID. ReportID 3 세대 기준 원본 앱 IL 재분석으로 확정한 값이다
  // (설계 스펙 2.4.1 절). 정지($B7)는 원본 앱 UI에도 없어 여기서도 넣지 않는다.
  Result := [
    E($CD, '재생/일시정지'),
    E($B6, '이전 곡'),
    E($B5, '다음 곡'),
    E($E2, '음소거'),
    E($E9, '볼륨 증가'),
    E($EA, '볼륨 감소')
  ];
end;

class function TKeyCodes.MouseEntries: TArray<TKeyCodeEntry>;

  function E(ACode: Byte; const AName: string): TKeyCodeEntry;
  begin
    Result.Code := ACode;
    Result.Name := AName;
  end;

begin
  // Code 는 장치가 받는 바이트가 아니라 MOUSE_* 내부 식별자다. 버튼과 휠은 실제 패킷에서
  // 서로 다른 자리를 쓰므로 코드값 하나로 표현할 수 없다 — 4바이트 HID 마우스 리포트로의
  // 변환은 MiniKB.Protocol.TMiniKBProtocol.BuildMouseKey 가 담당한다 (설계 스펙 2.4.1 절).
  Result := [
    E(MOUSE_LEFT, '왼쪽 버튼'),
    E(MOUSE_RIGHT, '오른쪽 버튼'),
    E(MOUSE_MIDDLE, '가운데 버튼'),
    E(MOUSE_WHEEL_UP, '휠 위로'),
    E(MOUSE_WHEEL_DOWN, '휠 아래로')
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
