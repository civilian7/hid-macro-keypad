unit Main;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  MiniKB.Types,
  MiniKB.HID,
  MiniKB.Model;
{$ENDREGION}

type
  TfrmMain = class(TForm)
    btnApply: TButton;
    btnConnect: TButton;
    btnDryRun: TButton;
    btnFlash: TButton;
    btnProbe: TButton;
    chkDryRun: TCheckBox;
    lblStatus: TLabel;
    memoLog: TMemo;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure btnApplyClick(Sender: TObject);
    procedure btnConnectClick(Sender: TObject);
    procedure btnDryRunClick(Sender: TObject);
    procedure btnFlashClick(Sender: TObject);
    procedure btnProbeClick(Sender: TObject);
  private
    FDevice: TMiniKBDevice;
    FProfile: TProfile;
    procedure Log(const AText: string);
    procedure UpdateDeviceStatus;
  public
    /// <summary>패킷 목록을 순서대로 장치에 전송한다. 드라이런이면 로그만 남기고 전송하지 않는다.</summary>
    /// <param name="APackets">전송할 패킷 배열</param>
    /// <returns>모두 성공하면 True. 하나라도 실패하면 그 지점에서 즉시 중단하고 False</returns>
    function SendPackets(const APackets: TArray<TKBPacket>): Boolean;
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.dfm}

{$REGION 'uses'}
uses
  SCLog,
  MiniKB.KeyCodes,
  MiniKB.Layout,
  MiniKB.Protocol;
{$ENDREGION}

{$REGION 'TfrmMain'}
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

  if SendPackets(LPackets) then
  begin
    Log('적용 완료 (휘발성 — 플래시에 저장하려면 [장치에 저장])');
    btnFlash.Enabled := not chkDryRun.Checked;
  end;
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

procedure TfrmMain.btnDryRunClick(Sender: TObject);
begin
  var LProfile := TProfile.Create;
  try
    var LBinding := TKeyBinding.Create;
    LBinding.ActionType := katKeyboard;
    LBinding.AddStep(MOD_CTRL or MOD_SHIFT, $16);  // Ctrl+Shift+S
    LProfile.SetBinding(1, 1, LBinding);

    var LPackets := TMiniKBProtocol.BuildAll(LProfile, [1, 2, 3, 4, 5, 6, 13, 14, 15]);

    memoLog.Lines.BeginUpdate;
    try
      Log(Format('--- 드라이런: 패킷 %d 개 ---', [Length(LPackets)]));
      for var LPacket in LPackets do
      begin
        Log(LPacket.ToHexString);
      end;
    finally
      memoLog.Lines.EndUpdate;
    end;
  finally
    LProfile.Free;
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

procedure TfrmMain.btnProbeClick(Sender: TObject);
const
  // F13 ~ F18 — 평소 쓰지 않는 키라 어느 물리 키가 눌렸는지 구별하기 좋다
  PROBE_CODES: array[0..5] of Byte = ($68, $69, $6A, $6B, $6C, $6D);
begin
  FProfile.ClearAll;

  for var I := 0 to High(PROBE_CODES) do
  begin
    var LBinding := TKeyBinding.Create;
    LBinding.ActionType := katKeyboard;
    LBinding.AddStep(0, PROBE_CODES[I]);
    FProfile.SetBinding(1, I + 1, LBinding);
  end;

  Log('실측 매핑 준비 완료 — 키 1~6 에 F13~F18. [적용] 후 [장치에 저장] 하세요');
end;

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  FDevice := TMiniKBDevice.Create;
  FProfile := TProfile.Create;
  UpdateDeviceStatus;
end;

procedure TfrmMain.FormDestroy(Sender: TObject);
begin
  FreeAndNil(FProfile);
  FreeAndNil(FDevice);
end;

procedure TfrmMain.Log(const AText: string);
begin
  memoLog.Lines.Add(AText);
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
end;
{$ENDREGION}

end.
