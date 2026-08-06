unit Main;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  Vcl.ExtCtrls,
  Vcl.Buttons,
  Vcl.Menus,
  MiniKB.Types,
  MiniKB.HID,
  MiniKB.KeyCodes,
  MiniKB.Model;
{$ENDREGION}

type
  /// <summary>메인 화면. 프로파일 목록·키패드·편집 패널·장치 조작을 한 화면에 묶는다.</summary>
  TfrmMain = class(TForm)
    btnAddStep: TButton;
    btnApply: TButton;
    btnCapture: TButton;
    btnCloneProfile: TButton;
    btnConnect: TButton;
    btnDeleteProfile: TButton;
    btnFlash: TButton;
    btnNewProfile: TButton;
    btnRemoveStep: TButton;
    btnRenameProfile: TButton;
    btnToggleLog: TButton;
    chkDryRun: TCheckBox;
    lblCodes: TLabel;
    lblProfiles: TLabel;
    lblSelected: TLabel;
    lblStatus: TLabel;
    lblSteps: TLabel;
    lstCodes: TListBox;
    lstProfiles: TListBox;
    lstSteps: TListBox;
    memoLog: TMemo;
    mmMain: TMainMenu;
    mniLEDConfig: TMenuItem;
    mniTools: TMenuItem;
    pnlCenter: TPanel;
    pnlDevice: TPanel;
    pnlEditor: TPanel;
    pnlKeypad: TPanel;
    pnlLog: TPanel;
    pnlProfiles: TPanel;
    rgActionType: TRadioGroup;
    splEditor: TSplitter;
    splProfiles: TSplitter;
    procedure btnAddStepClick(Sender: TObject);
    procedure btnApplyClick(Sender: TObject);
    procedure btnCaptureClick(Sender: TObject);
    procedure btnCloneProfileClick(Sender: TObject);
    procedure btnConnectClick(Sender: TObject);
    procedure btnDeleteProfileClick(Sender: TObject);
    procedure btnFlashClick(Sender: TObject);
    procedure btnNewProfileClick(Sender: TObject);
    procedure btnRemoveStepClick(Sender: TObject);
    procedure btnRenameProfileClick(Sender: TObject);
    procedure btnToggleLogClick(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure lstCodesDblClick(Sender: TObject);
    procedure lstProfilesClick(Sender: TObject);
    procedure mniLEDConfigClick(Sender: TObject);
    procedure rgActionTypeClick(Sender: TObject);
  private
    // 이 장치는 레이어별 저장소가 분리돼 있지 않다(실측 확인 — 설계 스펙 8.6절).
    // 프로토콜/모델 계층은 레이어 개념을 유지하므로 필드는 남겨두되 항상 1로 고정한다.
    FCurrentLayer: Byte;
    FDevice: TMiniKBDevice;
    FDirty: Boolean;
    FKeyButtons: TDictionary<Byte, TSpeedButton>;
    FLogExpanded: Boolean;
    FProfile: TProfile;
    FSelectedKeyNum: Byte;
    function  AskProfileName(const ACaption: string; const ADefault: string;
      const AExcludeName: string; out AName: string): Boolean;
    procedure BuildKeypad;
    function  CaptionOfKey(AKeyNum: Byte): string;
    /// <summary>키 조합 캡처를 시작한다. 캡처 완료 시 현재 선택된 키의 바인딩에 단계를 반영한다.</summary>
    /// <param name="AOverwrite">True 면 기존 단계를 모두 지우고 새 단계 하나만 남긴다.
    /// False 면 기존 단계 뒤에 새 단계를 이어 붙인다(매크로)</param>
    procedure CaptureKeyStep(AOverwrite: Boolean);
    procedure EnsureProfileSelected;
    function  EntriesOf(AType: TKeyActionType): TArray<TKeyCodeEntry>;
    /// <summary>DBT_DEVNODES_CHANGED 재탐색 신호를 받아 실제 연결 상태를 다시 확인하고 반영한다.</summary>
    /// <remarks>이 앱은 RegisterDeviceNotification 을 호출하지 않으므로(DBT_DEVTYP_DEVICEINTERFACE
    /// 알림 미등록) DBT_DEVICEARRIVAL/DBT_DEVICEREMOVECOMPLETE 는 우리 장치와 무관한 볼륨
    /// 이벤트로만 온다 — 등록 없이 모든 최상위 창에 오는 DBT_DEVNODES_CHANGED 를 대신 쓴다.
    /// 이 메시지는 시스템의 아무 장치 변화에나 오므로, FDevice.IsDevicePresent 로 실제 열거
    /// 상태를 직접 확인해 현재 상태(FDevice.IsConnected)와 다를 때만 연결/해제한다 — 무관한
    /// 장치 이벤트마다 매번 Connect/Disconnect 를 부르지 않는다. 연결 시도가 실패해도(예:
    /// 열거가 끝나기 전에 메시지가 온 경우) 조용히 로그만 남기고 오류 대화상자는 띄우지 않는다.</remarks>
    procedure HandleDeviceRescan;
    procedure KeyButtonClick(Sender: TObject);
    procedure Log(const AText: string);
    /// <summary>편집 내용을 파일에 저장하고 "장치에 아직 반영되지 않음" 표시를 켠다.</summary>
    /// <remarks>제목의 * 는 파일 미저장이 아니라 장치 미반영을 뜻한다. 그래서 플래시 버튼을
    /// 잠근다 — 이 상태로 구우면 이전에 적용된 내용이 구워지기 때문이다.</remarks>
    procedure MarkDirty;
    procedure RefreshEditor;
    procedure RefreshKeypad;
    procedure RefreshProfileList;
    procedure UpdateDeviceStatus;
    procedure UpdateTitle;
    /// <summary>핫플러그 브로드캐스트 메시지를 받아 HandleDeviceRescan 으로 넘긴다.</summary>
    procedure WMDeviceChange(var AMessage: TMessage); message WM_DEVICECHANGE;
  protected
    /// <summary>DPI(배율)가 바뀌면 동적으로 생성한 키패드 버튼을 새 배율로 다시 그린다.</summary>
    procedure ChangeScale(M: Integer; D: Integer; isDpiChange: Boolean); override;
  public
    /// <summary>패킷 목록을 순서대로 장치에 전송한다. 드라이런이면 로그만 남기고 전송하지 않는다.</summary>
    /// <param name="APackets">전송할 패킷 배열</param>
    /// <returns>모두 성공하면 True. 하나라도 실패하면 그 지점에서 즉시 중단하고 False</returns>
    function  SendPackets(const APackets: TArray<TKBPacket>): Boolean;
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.dfm}

{$REGION 'uses'}
uses
  System.IOUtils,
  System.UITypes,
  Vcl.Dialogs,
  SCLog,
  LEDConfig,
  MiniKB.Capture,
  MiniKB.Layout,
  MiniKB.Profile,
  MiniKB.Protocol;
{$ENDREGION}

const
  // 첫 실행에서 편집 대상이 없으면 곤란하므로 이 이름으로 하나 만들어 둔다
  DEFAULT_PROFILE_NAME = '기본';

  // 로그 패널 높이 — 96DPI 기준 논리값. 창 자체가 좁아졌으므로(ClientHeight=497) 펼침
  // 높이를 예전(160)보다 줄였다 — 그렇지 않으면 로그를 펼쳤을 때 lstCodes(키 목록)가
  // 음수 높이로 clamp 되어 사라진다. 산출 근거는 task-10-report.md 참조.
  LOG_HEIGHT_EXPANDED = 100;
  LOG_HEIGHT_COLLAPSED = 36;

  // Winapi.Windows/Winapi.Messages 에 선언이 없어 직접 선언한다 (WM_DEVICECHANGE 의 WParam 값).
  // RegisterDeviceNotification 을 등록하지 않았으므로 DBT_DEVICEARRIVAL/DBT_DEVICEREMOVECOMPLETE
  // 는 우리 HID 인터페이스에 대해서는 오지 않는다(볼륨 등 다른 장치 타입에만 옴) — 대신 미등록
  // 상태에서도 모든 최상위 창에 오는 DBT_DEVNODES_CHANGED 를 "재탐색 신호"로 쓴다.
  DBT_DEVNODES_CHANGED = $0007;

{$REGION 'TfrmMain'}
function TfrmMain.AskProfileName(const ACaption: string; const ADefault: string;
  const AExcludeName: string; out AName: string): Boolean;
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

  // 이름 변경 중인 자기 자신은 중복으로 보지 않는다
  if not SameText(AName, AExcludeName) and TProfileStore.Exists(AName) then
  begin
    MessageDlg(Format('"%s" 은(는) 이미 있습니다', [AName]), mtWarning, [mbOK], 0);
    Exit;
  end;

  Result := True;
end;

procedure TfrmMain.btnAddStepClick(Sender: TObject);
begin
  CaptureKeyStep(False);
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

  if not SendPackets(LPackets) then
  begin
    // 실패 지점 이전 패킷들은 이미 장치에 쓰였다 — 절반만 적용된 상태이므로 * 를 켜 두고
    // [장치에 저장]을 잠가, 이 반쪽짜리 매핑이 플래시에 영구 기록되지 않게 막는다
    FDirty := True;
    btnFlash.Enabled := False;
    UpdateTitle;
    Exit;
  end;

  if chkDryRun.Checked then
  begin
    // 드라이런은 한 바이트도 보내지 않았다 — 장치 상태는 그대로이므로 * 를 지우면 안 된다
    Log('드라이런 — 실제로 전송하지 않았습니다');
    Exit;
  end;

  Log('적용 완료 (휘발성 — 플래시에 저장하려면 [장치에 저장])');

  // 편집 내용이 장치에 올라갔으므로 제목의 * 를 지우고 플래시를 연다
  FDirty := False;
  UpdateTitle;
  btnFlash.Enabled := True;
end;

procedure TfrmMain.btnCaptureClick(Sender: TObject);
begin
  CaptureKeyStep(True);
end;

procedure TfrmMain.btnCloneProfileClick(Sender: TObject);
begin
  if lstProfiles.ItemIndex < 0 then
  begin
    Exit;
  end;

  var LName := '';
  if not AskProfileName('프로파일 복제', FProfile.Name + ' 사본', '', LName) then
  begin
    Exit;
  end;

  var LOldName := FProfile.Name;
  FProfile.Name := LName;
  TProfileStore.Save(FProfile);
  FProfile.Name := LOldName;

  RefreshProfileList;
end;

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

  // 지운 것이 편집 중이던 프로파일이면 다른 것을 골라 편집 대상을 유지한다. 마지막 하나였다면
  // 기본 프로파일을 새로 만든다 — FProfile 이 지워진 프로파일을 계속 가리키면 다음 편집에서
  // TProfileStore.Save 가 그 파일을 되살린다
  if Assigned(FProfile) and SameText(LName, FProfile.Name) then
  begin
    EnsureProfileSelected;
  end
  else
  begin
    RefreshProfileList;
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

procedure TfrmMain.btnNewProfileClick(Sender: TObject);
begin
  var LName := '';
  if not AskProfileName('새 프로파일', '새 프로파일', '', LName) then
  begin
    Exit;
  end;

  var LProfile := TProfile.Create;
  try
    LProfile.Name := LName;
    TProfileStore.Save(LProfile);
  finally
    LProfile.Free;
  end;

  RefreshProfileList;
  lstProfiles.ItemIndex := lstProfiles.Items.IndexOf(LName);
  lstProfilesClick(nil);
end;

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
  RefreshKeypad;
  MarkDirty;
end;

procedure TfrmMain.btnRenameProfileClick(Sender: TObject);
begin
  if lstProfiles.ItemIndex < 0 then
  begin
    Exit;
  end;

  var LOldName := FProfile.Name;
  var LName := '';
  if not AskProfileName('이름 변경', LOldName, LOldName, LName) then
  begin
    Exit;
  end;

  // 이름이 그대로면 저장 직후 같은 파일을 지우게 된다. Windows 파일 이름은 대소문자를
  // 구분하지 않으므로 대소문자만 바꾼 경우도 여기 해당된다 — 조용히 무시하면 사용자가
  // "왜 안 바뀌지" 하고 헷갈릴 수 있어 이유를 알려준다.
  if SameText(LName, LOldName) then
  begin
    if not SameStr(LName, LOldName) then
    begin
      MessageDlg('Windows 파일 이름은 대소문자를 구분하지 않아 대소문자만 다른 이름으로는 변경할 수 없습니다.',
        mtInformation, [mbOK], 0);
    end;

    Exit;
  end;

  FProfile.Name := LName;
  TProfileStore.Save(FProfile);
  TProfileStore.Delete(LOldName);

  RefreshProfileList;
  lstProfiles.ItemIndex := lstProfiles.Items.IndexOf(LName);
  UpdateTitle;
end;

procedure TfrmMain.btnToggleLogClick(Sender: TObject);
begin
  FLogExpanded := not FLogExpanded;

  if FLogExpanded then
  begin
    pnlLog.Height := MulDiv(LOG_HEIGHT_EXPANDED, CurrentPPI, 96);
    btnToggleLog.Caption := '로그 접기';
  end
  else
  begin
    pnlLog.Height := MulDiv(LOG_HEIGHT_COLLAPSED, CurrentPPI, 96);
    btnToggleLog.Caption := '로그 펼치기';
  end;
end;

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
    LButton.ShowHint := True;
    LButton.OnClick := KeyButtonClick;
    LButton.SetBounds(
      MulDiv(GAP + LSlot.Col * (BTN_W + GAP), CurrentPPI, 96),
      MulDiv(GAP + LSlot.Row * (BTN_H + GAP), CurrentPPI, 96),
      MulDiv(BTN_W, CurrentPPI, 96),
      MulDiv(BTN_H, CurrentPPI, 96));

    FKeyButtons.Add(LSlot.KeyNum, LButton);
  end;

  // 선택된 키가 이 배치에 없으면 첫 키를 고른다 — 편집 대상이 항상 하나는 있게 한다
  if not FKeyButtons.ContainsKey(FSelectedKeyNum) then
  begin
    FSelectedKeyNum := 0;

    var LSlots := TMiniKBLayout.SlotsOf(FProfile.LayoutID);
    if Length(LSlots) > 0 then
    begin
      FSelectedKeyNum := LSlots[0].KeyNum;
    end;
  end;

  var LSelected: TSpeedButton;
  if FKeyButtons.TryGetValue(FSelectedKeyNum, LSelected) then
  begin
    LSelected.Down := True;
  end;

  RefreshKeypad;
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

procedure TfrmMain.CaptureKeyStep(AOverwrite: Boolean);
var
  LKeyNum: Byte;
  LOverwrite: Boolean;
begin
  if FSelectedKeyNum = 0 then
  begin
    Exit;
  end;

  LKeyNum := FSelectedKeyNum;
  LOverwrite := AOverwrite;

  btnCapture.Caption := '조합을 누르세요…';
  btnCapture.Enabled := False;
  btnAddStep.Enabled := False;

  // Start 가 실패하면(SetWindowsHookEx 실패) 예외가 나가면서 버튼이 비활성인 채로
  // 남는다. 아래 try/except 가 그 경우 버튼을 되돌린다.
  try
    TKeyCapture.Start(
      procedure(AResult: TCaptureResult)
      begin
        var LBinding := FProfile.Binding[FCurrentLayer, LKeyNum];
        if not Assigned(LBinding) then
        begin
          LBinding := TKeyBinding.Create;
          LBinding.ActionType := katKeyboard;
          FProfile.SetBinding(FCurrentLayer, LKeyNum, LBinding);
        end;

        if LOverwrite then
        begin
          LBinding.ClearSteps;
        end;

        LBinding.AddStep(AResult.Mods, AResult.Code);

        btnCapture.Caption := '키 녹음';
        btnCapture.Enabled := True;
        RefreshEditor;
        RefreshKeypad;
        MarkDirty;
      end);
  except
    on E: Exception do
    begin
      btnCapture.Caption := '키 녹음';
      btnCapture.Enabled := True;
      RefreshEditor;
      TSCLog.Instance.Error(Format('키 캡처 시작 실패: %s: %s',
        [E.ClassName, E.Message]), 'UI');
      Log('키 녹음을 시작할 수 없습니다 — ' + E.Message);
    end;
  end;
end;

procedure TfrmMain.ChangeScale(M: Integer; D: Integer; isDpiChange: Boolean);
begin
  inherited ChangeScale(M, D, isDpiChange);

  if isDpiChange then
  begin
    // 배율이 바뀌면 동적으로 만든 키패드 버튼은 스스로 다시 스케일되지 않으므로 새로 그린다
    BuildKeypad;
  end;
end;

procedure TfrmMain.EnsureProfileSelected;
begin
  RefreshProfileList;

  // 프로파일이 하나도 없으면 기본 프로파일을 만들어 둔다 — 편집 대상이 없으면 아무것도 할 수 없다
  if lstProfiles.Items.Count = 0 then
  begin
    var LProfile := TProfile.Create;
    try
      LProfile.Name := DEFAULT_PROFILE_NAME;
      TProfileStore.Save(LProfile);
    finally
      LProfile.Free;
    end;

    RefreshProfileList;
  end;

  if lstProfiles.Items.Count > 0 then
  begin
    lstProfiles.ItemIndex := 0;
    lstProfilesClick(nil);
  end;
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

procedure TfrmMain.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  // 캡처 중에 폼이 닫히면 로우레벨 훅이 남아 시스템 전체 키 입력에 영향을 줄 수 있다
  TKeyCapture.Stop;
end;

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  FDevice := TMiniKBDevice.Create;
  FKeyButtons := TDictionary<Byte, TSpeedButton>.Create;
  FCurrentLayer := 1;   // 레이어 미지원 장치 — 항상 1 (private 필드 주석 참조)
  FSelectedKeyNum := 0;
  FDirty := False;
  FLogExpanded := False;   // 기본은 접힌 상태 — .dfm 의 pnlLog.Height/btnToggleLog.Caption 과 짝을 맞춘다

  // 첫 실행이면 여기서 기본 프로파일이 만들어지고 선택된다
  EnsureProfileSelected;

  // 목록이 비었거나 로드에 실패했으면 빈 프로파일로라도 편집을 시작한다
  if not Assigned(FProfile) then
  begin
    FProfile := TProfile.Create;
    UpdateTitle;
    BuildKeypad;
    RefreshEditor;
  end;

  UpdateDeviceStatus;
end;

procedure TfrmMain.FormDestroy(Sender: TObject);
begin
  // 버튼의 소유자는 폼이므로 딕셔너리는 참조만 버린다
  FreeAndNil(FKeyButtons);
  FreeAndNil(FProfile);
  FreeAndNil(FDevice);
end;

procedure TfrmMain.HandleDeviceRescan;
begin
  if FDevice.IsConnected then
  begin
    // 실제로 아직 열거되면 이 메시지는 다른 장치 얘기다 — 멀쩡한 연결을 건드리지 않는다
    if FDevice.IsDevicePresent then
    begin
      Exit;
    end;

    FDevice.Disconnect;
    Log('장치 연결이 해제되었습니다');
  end
  else
  begin
    // 실제로 아직 없으면 이 메시지는 다른 장치 얘기다 — 할 일이 없다
    if not FDevice.IsDevicePresent then
    begin
      Exit;
    end;

    // 장치를 꽂아도 윈도우가 열거를 끝내기 전에 이 메시지가 올 수 있다. 실패해도 오류
    // 대화상자 없이 조용히 로그만 남긴다 — 사용자가 [연결] 버튼으로 다시 시도할 수 있다.
    if FDevice.Connect then
    begin
      Log(Format('장치가 연결되었습니다 (ReportID %d)', [FDevice.ReportID]));
    end
    else
    begin
      TSCLog.Instance.Warn('핫플러그 연결 시도 실패 — 장치 열거가 아직 끝나지 않았을 수 있습니다', 'HID');
      Exit;   // 상태가 실제로 바뀌지 않았으므로 UpdateDeviceStatus 를 부를 필요 없다
    end;
  end;

  UpdateDeviceStatus;
end;

procedure TfrmMain.KeyButtonClick(Sender: TObject);
begin
  FSelectedKeyNum := Byte(TComponent(Sender).Tag);
  RefreshEditor;
end;

procedure TfrmMain.Log(const AText: string);
begin
  memoLog.Lines.Add(AText);
end;

procedure TfrmMain.lstCodesDblClick(Sender: TObject);
begin
  if (FSelectedKeyNum = 0) or (lstCodes.ItemIndex < 0) then
  begin
    Exit;
  end;

  var LType := TKeyActionType(rgActionType.ItemIndex);
  var LEntries := EntriesOf(LType);
  var LCode := LEntries[lstCodes.ItemIndex].Code;

  var LBinding := FProfile.Binding[FCurrentLayer, FSelectedKeyNum];
  if not Assigned(LBinding) then
  begin
    LBinding := TKeyBinding.Create;
    LBinding.ActionType := LType;
    FProfile.SetBinding(FCurrentLayer, FSelectedKeyNum, LBinding);
  end;

  if LType in [katMedia, katMouse] then
  begin
    // 멀티미디어·마우스는 단계가 하나뿐이므로 새로 고른 코드가 기존 단계를 덮어쓴다
    LBinding.ClearSteps;
  end;

  LBinding.AddStep(0, LCode);

  RefreshEditor;
  RefreshKeypad;
  MarkDirty;
end;

procedure TfrmMain.lstProfilesClick(Sender: TObject);
begin
  if lstProfiles.ItemIndex < 0 then
  begin
    Exit;
  end;

  // 캡처 대기("조합을 누르세요…") 중에 프로파일을 바꾸면, 곧이어 눌리는 키가 새 프로파일의
  // 옛 선택 키에 떨어진다 — 덮어쓰기 캡처면 그 키의 기존 매핑을 조용히 지워버린다.
  // 훅은 마우스를 삼키지 않으므로 이 클릭 자체가 그 상황을 만들 수 있어 먼저 중단한다.
  if TKeyCapture.IsCapturing then
  begin
    TKeyCapture.Stop;
    btnCapture.Caption := '키 녹음';
    Log('프로파일을 바꿔 키 녹음 대기를 취소했습니다');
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

  // 새로 연 프로파일은 아직 장치에 올라가지 않았다
  FDirty := False;
  btnFlash.Enabled := False;
  UpdateTitle;

  BuildKeypad;
  RefreshEditor;
end;

procedure TfrmMain.MarkDirty;
begin
  FDirty := True;
  btnFlash.Enabled := False;
  UpdateTitle;

  // 편집 내용은 즉시 파일에 저장한다. 별도의 저장 버튼을 두지 않는다.
  TProfileStore.Save(FProfile);
end;

procedure TfrmMain.mniLEDConfigClick(Sender: TObject);
begin
  TfrmLEDConfig.Execute(FDevice, FCurrentLayer);
end;

procedure TfrmMain.RefreshEditor;
const
  // 멀티미디어·마우스는 단계가 하나뿐이라 MAX_KEY_STEPS(5) 표시가 어색하다 — 별도 상한 표시
  SINGLE_STEP_MAX = 1;
begin
  var LStepCount := 0;

  if not Assigned(FProfile) or (FSelectedKeyNum = 0) then
  begin
    lblSelected.Caption := '선택: 없음';
    lstSteps.Items.Clear;
    lstCodes.Items.Clear;
    lblSteps.Caption := Format('매크로 단계 (%d/%d)', [LStepCount, MAX_KEY_STEPS]);
    btnCapture.Enabled := False;
    btnAddStep.Enabled := False;
    Exit;
  end;

  var LBinding := FProfile.Binding[FCurrentLayer, FSelectedKeyNum];
  var LType := katKeyboard;

  lblSelected.Caption := Format('선택: %s', [CaptionOfKey(FSelectedKeyNum)]);

  // katLED 는 키 단위 동작이 아니어서 라디오 항목에 없다 — 범위를 벗어나면 키보드로 본다
  if Assigned(LBinding) and (Ord(LBinding.ActionType) < rgActionType.Items.Count) then
  begin
    LType := LBinding.ActionType;
  end;

  rgActionType.ItemIndex := Ord(LType);

  lstSteps.Items.BeginUpdate;
  try
    lstSteps.Items.Clear;

    if Assigned(LBinding) then
    begin
      LStepCount := Length(LBinding.Steps);

      for var I := 0 to High(LBinding.Steps) do
      begin
        lstSteps.Items.Add(Format('%d  %s%s', [
          I + 1,
          TKeyCodes.ModsToString(LBinding.Steps[I].Mods),
          TKeyCodes.NameOf(EntriesOf(LBinding.ActionType), LBinding.Steps[I].Code)]));
      end;
    end;
  finally
    lstSteps.Items.EndUpdate;
  end;

  lstCodes.Items.BeginUpdate;
  try
    lstCodes.Items.Clear;

    for var LEntry in EntriesOf(LType) do
    begin
      lstCodes.Items.Add(LEntry.Name);
    end;
  finally
    lstCodes.Items.EndUpdate;
  end;

  if LType = katKeyboard then
  begin
    // 단계 추가는 매크로 전용 — 최대치에 도달하면 더 늘릴 수 없다는 것을 캡션과 버튼 상태로 알린다
    lblSteps.Caption := Format('매크로 단계 (%d/%d)', [LStepCount, MAX_KEY_STEPS]);
    btnCapture.Enabled := True;
    btnAddStep.Enabled := LStepCount < MAX_KEY_STEPS;
  end
  else
  begin
    // 멀티미디어·마우스는 키보드로 누를 수 없어 캡처가 불가능하다 — lstCodes 에서만 고른다
    lblSteps.Caption := Format('선택된 동작 (%d/%d)', [LStepCount, SINGLE_STEP_MAX]);
    btnCapture.Enabled := False;
    btnAddStep.Enabled := False;
  end;
end;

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
    // 버튼이 좁아 잘릴 수 있으므로 전체 내용을 힌트로도 보여준다
    LPair.Value.Hint := StringReplace(LCaption, sLineBreak, ' — ', [rfReplaceAll]);
  end;
end;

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

procedure TfrmMain.rgActionTypeClick(Sender: TObject);
begin
  if FSelectedKeyNum = 0 then
  begin
    Exit;
  end;

  var LNewType := TKeyActionType(rgActionType.ItemIndex);
  var LBinding := FProfile.Binding[FCurrentLayer, FSelectedKeyNum];
  var LChanged := False;

  if not Assigned(LBinding) then
  begin
    LBinding := TKeyBinding.Create;
    LBinding.ActionType := LNewType;
    FProfile.SetBinding(FCurrentLayer, FSelectedKeyNum, LBinding);
    LChanged := True;
  end
  else
  if LBinding.ActionType <> LNewType then
  begin
    // 타입이 바뀌면 기존 단계는 의미가 없다 — 지운다
    LBinding.ActionType := LNewType;
    LBinding.ClearSteps;
    LChanged := True;
  end;

  RefreshEditor;
  RefreshKeypad;

  if LChanged then
  begin
    MarkDirty;
  end;
end;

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

  // LED 설정은 장치 상태를 직접 바꾸는 명령이라 미연결 상태에서는 의미가 없다
  mniLEDConfig.Enabled := FDevice.IsConnected;
end;

procedure TfrmMain.UpdateTitle;
begin
  var LName := '';
  if Assigned(FProfile) then
  begin
    LName := FProfile.Name;
  end;

  // * 는 "파일 미저장"이 아니라 "장치에 아직 반영되지 않음"을 뜻한다
  if FDirty then
  begin
    Caption := Format('HIDKeyboard — %s *', [LName]);
  end
  else
  begin
    Caption := Format('HIDKeyboard — %s', [LName]);
  end;
end;

procedure TfrmMain.WMDeviceChange(var AMessage: TMessage);
begin
  inherited;

  if AMessage.WParam = DBT_DEVNODES_CHANGED then
  begin
    HandleDeviceRescan;
  end;
end;
{$ENDREGION}

end.
