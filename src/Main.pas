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
  MiniKB.HID;
{$ENDREGION}

type
  TfrmMain = class(TForm)
    btnConnect: TButton;
    btnDryRun: TButton;
    lblStatus: TLabel;
    memoLog: TMemo;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure btnConnectClick(Sender: TObject);
    procedure btnDryRunClick(Sender: TObject);
  private
    FDevice: TMiniKBDevice;
    procedure Log(const AText: string);
    procedure UpdateDeviceStatus;
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.dfm}

{$REGION 'uses'}
uses
  SCLog,
  MiniKB.Model,
  MiniKB.Protocol,
  MiniKB.KeyCodes;
{$ENDREGION}

{$REGION 'TfrmMain'}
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

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  FDevice := TMiniKBDevice.Create;
  UpdateDeviceStatus;
end;

procedure TfrmMain.FormDestroy(Sender: TObject);
begin
  FreeAndNil(FDevice);
end;

procedure TfrmMain.Log(const AText: string);
begin
  memoLog.Lines.Add(AText);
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
