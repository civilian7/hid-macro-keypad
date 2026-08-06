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
    // 물리 키 번호와 위치의 대응은 Task 3 Step 4 에서 실측해 확정됐다(설계 스펙 8.1 절)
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
