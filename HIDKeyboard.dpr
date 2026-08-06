program HIDKeyboard;

uses
  Vcl.Forms,
  Main in 'src\Main.pas' {frmMain},
  LEDConfig in 'src\LEDConfig.pas' {frmLEDConfig},
  MiniKB.Types in 'src\MiniKB.Types.pas',
  MiniKB.HID in 'src\MiniKB.HID.pas',
  MiniKB.KeyCodes in 'src\MiniKB.KeyCodes.pas',
  MiniKB.Capture in 'src\MiniKB.Capture.pas',
  MiniKB.Model in 'src\MiniKB.Model.pas',
  MiniKB.Protocol in 'src\MiniKB.Protocol.pas',
  MiniKB.Layout in 'src\MiniKB.Layout.pas',
  MiniKB.Profile in 'src\MiniKB.Profile.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TfrmMain, frmMain);
  Application.Run;
end.
