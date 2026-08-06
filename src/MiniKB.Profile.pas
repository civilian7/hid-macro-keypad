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
    /// <summary>프로파일 파일을 삭제한다. 없으면 아무 동작도 하지 않는다.</summary>
    class procedure Delete(const AName: string); static;
    /// <summary>해당 이름의 프로파일이 존재하는지 여부.</summary>
    class function  Exists(const AName: string): Boolean; static;
    /// <summary>저장된 프로파일 이름 목록을 반환한다.</summary>
    class function  List: TArray<string>; static;
    /// <summary>프로파일을 읽어 반환한다. 호출자가 해제 책임을 진다.</summary>
    /// <param name="AName">프로파일 이름 (확장자 제외)</param>
    /// <returns>읽어들인 프로파일</returns>
    /// <exception cref="EProfileLoadError">파일이 없거나 JSON 파싱에 실패한 경우 발생</exception>
    class function  Load(const AName: string): TProfile; static;
    /// <summary>프로파일이 저장되는 디렉터리 경로. 없으면 생성한다.</summary>
    class function  ProfileDir: string; static;
    /// <summary>프로파일을 파일로 저장한다. 같은 이름이 있으면 덮어쓴다.</summary>
    class procedure Save(const AProfile: TProfile); static;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.JSON,
  SCLog,
  MiniKB.Types;
{$ENDREGION}

const
  TYPE_NAMES: array[TKeyActionType] of string = ('keyboard', 'media', 'mouse', 'led');

function ParseActionType(const AText: string): TKeyActionType;
begin
  for var LType := Low(TKeyActionType) to High(TKeyActionType) do
  begin
    if SameText(TYPE_NAMES[LType], AText) then
    begin
      // katLED 는 키 단위 바인딩이 아니라 $B0 전역 커맨드다(BuildLEDMode 참조) — 프로파일에
      // 저장되는 타입이 아니므로, 파일에 남아 있더라도(구버전 파일 등) 키보드로 강제한다.
      // 강제하지 않으면 BuildKey 의 else 분기가 이걸 BuildKeyboardKey 로 보내 타입 니블 8
      // 자리에 키 번호가 실린 잘못된 패킷을 만든다.
      if LType = katLED then
      begin
        Exit(katKeyboard);
      end;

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

  var LValue: TJSONValue;
  try
    LValue := TJSONObject.ParseJSONValue(TFile.ReadAllText(LPath, TEncoding.UTF8));
  except
    on E: Exception do
    begin
      raise EProfileLoadError.CreateFmt('프로파일 파일을 읽을 수 없습니다: %s (%s: %s)',
        [LPath, E.ClassName, E.Message]);
    end;
  end;

  if not Assigned(LValue) then
  begin
    raise EProfileLoadError.CreateFmt('프로파일 JSON 파싱에 실패했습니다: %s', [LPath]);
  end;

  // 최상위 값이 객체가 아니면(배열·문자열 등) 캐스팅할 수 없다 — 캐스팅 실패로 예외가
  // 나가기 전에 파싱된 값부터 해제해 누수를 막는다
  if not (LValue is TJSONObject) then
  begin
    LValue.Free;
    raise EProfileLoadError.CreateFmt('프로파일 최상위 값이 객체가 아닙니다: %s', [LPath]);
  end;

  var LRoot := TJSONObject(LValue);

  try
    Result := TProfile.Create;
    try
      // 파일명이 프로파일의 정체성이다(스펙 5절) — List/Save/Delete 가 전부 파일명 기준이다.
      // 파일 내용의 name 을 쓰면, 파일을 탐색기에서 복사했을 때(예: 기본.json -> 백업.json)
      // "백업" 을 열어 편집한 내용이 저장 시 원본 기본.json 에 덮어써진다. name 필드는 사람이
      // 파일을 열어볼 때를 위해 계속 쓰기만 하고(Save 참조) 읽지는 않는다.
      Result.Name := AName;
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
