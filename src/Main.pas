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
    lblStatus: TLabel;
    memoLog: TMemo;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure btnConnectClick(Sender: TObject);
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
  SCLog;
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
