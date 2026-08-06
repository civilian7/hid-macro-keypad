unit LEDConfig;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  Vcl.ExtCtrls,
  MiniKB.HID;
{$ENDREGION}

type
  /// <summary>LED 모드를 설정하는 모달 다이얼로그.</summary>
  /// <remarks>
  /// LED 는 키 번호가 아니라 $B0 전역 커맨드이고 프로파일에 저장되지 않으며 장치의 현재
  /// 상태만 바꾼다. 그래서 메인 화면 편집 흐름과 분리된 별도 다이얼로그로 둔다.
  /// 근거는 설계 스펙 8.4.1 절.
  /// </remarks>
  TfrmLEDConfig = class(TForm)
    btnApplyLED: TButton;
    btnClose: TButton;
    rgMode: TRadioGroup;
    procedure btnApplyLEDClick(Sender: TObject);
    procedure btnCloseClick(Sender: TObject);
  private
    FDevice: TMiniKBDevice;
    FLayer: Byte;
  public
    /// <summary>LED 설정 다이얼로그를 모달로 띄운다.</summary>
    /// <param name="ADevice">전송에 사용할 장치. 연결되어 있어야 한다</param>
    /// <param name="ALayer">LED 모드를 적용할 레이어</param>
    class procedure Execute(ADevice: TMiniKBDevice; ALayer: Byte); static;
  end;

implementation

{$R *.dfm}

{$REGION 'uses'}
uses
  System.UITypes,
  Vcl.Dialogs,
  SCLog,
  MiniKB.Types,
  MiniKB.Protocol;
{$ENDREGION}

{$REGION 'TfrmLEDConfig'}
procedure TfrmLEDConfig.btnApplyLEDClick(Sender: TObject);
begin
  if rgMode.ItemIndex < 0 then
  begin
    Exit;
  end;

  var LMode := Byte(rgMode.ItemIndex);

  try
    if not FDevice.WritePacket(TMiniKBProtocol.BuildLEDMode(FLayer, LMode)) then
    begin
      TSCLog.Instance.Error(Format('LED 모드 전송 실패 (모드 %d)', [LMode]), 'LED');
      MessageDlg('LED 모드를 장치로 보내지 못했습니다', mtError, [mbOK], 0);
      Exit;
    end;

    // LED 모드도 플래시에 저장해야 전원을 뺐다 꽂아도 유지된다
    if not FDevice.WritePacket(TMiniKBProtocol.BuildFlashSave) then
    begin
      TSCLog.Instance.Error('LED 모드 플래시 저장 실패', 'LED');
      MessageDlg('LED 모드를 적용했지만 플래시 저장에 실패했습니다 — 전원을 다시 연결하면 이전 상태로 돌아갑니다',
        mtWarning, [mbOK], 0);
      Exit;
    end;

    MessageDlg('LED 설정을 적용했습니다', mtInformation, [mbOK], 0);
  except
    on E: EHIDKeyboardError do
    begin
      TSCLog.Instance.Error(Format('LED 설정 전송 중 예외: %s: %s', [E.ClassName, E.Message]), 'LED');
      MessageDlg('LED 설정을 장치로 보내지 못했습니다 — ' + E.Message, mtError, [mbOK], 0);
    end;
  end;
end;

procedure TfrmLEDConfig.btnCloseClick(Sender: TObject);
begin
  Close;
end;

class procedure TfrmLEDConfig.Execute(ADevice: TMiniKBDevice; ALayer: Byte);
begin
  var LForm := TfrmLEDConfig.Create(nil);
  try
    LForm.FDevice := ADevice;
    LForm.FLayer := ALayer;
    LForm.ShowModal;
  finally
    LForm.Free;
  end;
end;
{$ENDREGION}

end.
