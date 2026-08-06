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
