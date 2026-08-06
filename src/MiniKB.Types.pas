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
  /// <remarks>
  /// 장치의 순번 필드는 0~5 이고 순번 0 은 헤더로 쓰이므로 실제 단계는 5 개다.
  /// </remarks>
  MAX_KEY_STEPS = 5;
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
