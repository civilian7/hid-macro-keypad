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
    /// 이 장치는 레이어를 지원하지 않는다(매핑 저장소가 한 벌뿐이고 0xA1 전환 명령이
    /// 무시됨 — 스펙 8.6 절). 따라서 레이어 1(ACTIVE_LAYER)만 전송한다: 레이어 전환
    /// 패킷을 앞세우고, 지정된 모든 키 번호에 대해 패킷을 만든다.
    /// 바인딩이 없는 키에는 빈 키 패킷을 넣어 장치에 남은 이전 설정을 지운다.
    /// 플래시 저장 패킷은 포함하지 않는다 — 호출자가 BuildFlashSave 로 별도 전송한다.
    /// </remarks>
    /// <param name="AProfile">변환할 프로파일</param>
    /// <param name="AKeyNumbers">덮어쓸 대상 키 번호 목록</param>
    /// <returns>전송 순서대로 정렬된 패킷 배열</returns>
    class function BuildAll(const AProfile: TProfile;
      const AKeyNumbers: TArray<Byte>): TArray<TKBPacket>; static;
    /// <summary>매핑을 지우는 빈 키 패킷을 만든다.</summary>
    class function BuildEmptyKey(ALayer: Byte; AKeyNum: Byte): TKBPacket; static;
    /// <summary>플래시 저장 패킷(0xAA 0xAA)을 만든다.</summary>
    class function BuildFlashSave: TKBPacket; static;
    /// <summary>키 하나에 대한 패킷들을 만든다. 키타입에 따라 완전히 다른 패킷 구조로 갈라진다 —
    /// 키보드는 헤더 + N단계(N+1개 패킷), 멀티미디어·마우스는 패킷 하나뿐이다. 근거는
    /// 설계 스펙 2.4.1 절.</summary>
    class function BuildKey(const ABinding: TKeyBinding; ALayer: Byte;
      AKeyNum: Byte): TArray<TKBPacket>; static;
    /// <summary>키보드 조합 키 패킷들을 만든다. 순번 0 은 헤더이고 실제 단계는 순번 1 부터이므로
    /// 조합 N 개면 패킷은 N+1 개가 나간다.</summary>
    class function BuildKeyboardKey(const ABinding: TKeyBinding; ALayer: Byte;
      AKeyNum: Byte): TArray<TKBPacket>; static;
    /// <summary>레이어 전환 패킷(0xA1)을 만든다.</summary>
    class function BuildLayerSwitch(ALayer: Byte): TKBPacket; static;
    /// <summary>LED 모드 설정 패킷을 만든다.</summary>
    /// <remarks>
    /// LED 는 키 번호가 아니라 $B0 전역 커맨드다. 모드 번호가 [2] 자리에 들어가며
    /// 패킷 하나로 끝난다. 근거는 설계 스펙 2.4.1 / 8.4.1 절.
    /// </remarks>
    /// <param name="ALayer">적용할 레이어. 이 장치는 레이어를 무시하지만 프로토콜 형식은 유지한다</param>
    /// <param name="AMode">LED 모드 (0 꺼짐 / 1 항상 켜짐 / 2 순차 점등)</param>
    class function BuildLEDMode(ALayer: Byte; AMode: Byte): TKBPacket; static;
    /// <summary>멀티미디어 키 패킷 하나를 만든다.</summary>
    /// <remarks>
    /// 멀티미디어는 순번·헤더 개념이 없고 패킷 하나로 끝난다. Consumer Page usage 코드가
    /// [2] 자리에 들어간다. 근거는 설계 스펙 2.4.1 절.
    /// </remarks>
    class function BuildMediaKey(const ABinding: TKeyBinding; ALayer: Byte;
      AKeyNum: Byte): TKBPacket; static;
    /// <summary>마우스 동작 패킷 하나를 만든다.</summary>
    /// <remarks>
    /// 마우스도 패킷 하나로 끝나며, [2]~[5] 가 표준 HID 마우스 리포트(버튼/X/Y/휠)다.
    /// 바인딩의 Code 는 MOUSE_* 내부 식별자이며 여기서 실제 바이트로 펼친다.
    /// 근거는 설계 스펙 2.4.1 절.
    /// </remarks>
    class function BuildMouseKey(const ABinding: TKeyBinding; ALayer: Byte;
      AKeyNum: Byte): TKBPacket; static;
    /// <summary>핑 패킷(0x00 0x00)을 만든다.</summary>
    class function BuildPing: TKBPacket; static;
  end;

implementation

{$REGION 'uses'}
uses
  MiniKB.KeyCodes;
{$ENDREGION}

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
  // Download_Click 의 IL 은 키타입 니블에 따라 완전히 다른 네 경로로 갈라진다 — 순번·헤더
  // 개념은 키보드에만 있다. 근거는 설계 스펙 2.4.1 절.
  case ABinding.ActionType of
    katMedia:
      Result := [BuildMediaKey(ABinding, ALayer, AKeyNum)];
    katMouse:
      Result := [BuildMouseKey(ABinding, ALayer, AKeyNum)];
  else
    Result := BuildKeyboardKey(ABinding, ALayer, AKeyNum);
  end;
end;

class function TMiniKBProtocol.BuildKeyboardKey(const ABinding: TKeyBinding; ALayer: Byte;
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

class function TMiniKBProtocol.BuildLEDMode(ALayer: Byte; AMode: Byte): TKBPacket;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Data[0] := $B0;
  Result.Data[1] := (ALayer shl 4) or katLED.ToProtocolCode;
  Result.Data[2] := AMode;
end;

class function TMiniKBProtocol.BuildMediaKey(const ABinding: TKeyBinding; ALayer: Byte;
  AKeyNum: Byte): TKBPacket;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Data[0] := AKeyNum;
  Result.Data[1] := (ALayer shl 4) or ABinding.ActionType.ToProtocolCode;

  // 방어적 처리 — BuildAll 은 단계가 있을 때만 부르지만, 멀티미디어는 애초에 단계가
  // 하나뿐이므로 첫 단계만 쓰고 나머지는 무시한다.
  if Length(ABinding.Steps) > 0 then
  begin
    Result.Data[2] := ABinding.Steps[0].Code;
  end;
end;

class function TMiniKBProtocol.BuildMouseKey(const ABinding: TKeyBinding; ALayer: Byte;
  AKeyNum: Byte): TKBPacket;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Data[0] := AKeyNum;
  Result.Data[1] := (ALayer shl 4) or ABinding.ActionType.ToProtocolCode;

  if Length(ABinding.Steps) = 0 then
  begin
    Exit;
  end;

  // 방어적 처리 — 마우스도 단계가 하나뿐이므로 첫 단계만 쓴다. Code 는 MOUSE_* 내부
  // 식별자이며 여기서 표준 HID 마우스 리포트([2]=버튼비트 [3]=X [4]=Y [5]=휠)로 펼친다.
  case ABinding.Steps[0].Code of
    MOUSE_LEFT:
      Result.Data[2] := 1;
    MOUSE_RIGHT:
      Result.Data[2] := 2;
    MOUSE_MIDDLE:
      Result.Data[2] := 4;
    MOUSE_WHEEL_UP:
      Result.Data[5] := 1;
    MOUSE_WHEEL_DOWN:
      Result.Data[5] := $FF;
  end;
end;

class function TMiniKBProtocol.BuildPing: TKBPacket;
begin
  FillChar(Result, SizeOf(Result), 0);
end;
{$ENDREGION}

end.
