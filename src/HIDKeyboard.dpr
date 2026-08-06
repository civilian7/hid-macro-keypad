program HIDKeyboard;

uses
  Vcl.Forms,
  Main in 'Main.pas' {frmMain},
  LEDConfig in 'LEDConfig.pas' {frmLEDConfig},
  MiniKB.Types in 'MiniKB.Types.pas',
  MiniKB.HID in 'MiniKB.HID.pas',
  MiniKB.KeyCodes in 'MiniKB.KeyCodes.pas',
  MiniKB.Capture in 'MiniKB.Capture.pas',
  MiniKB.Model in 'MiniKB.Model.pas',
  MiniKB.Protocol in 'MiniKB.Protocol.pas',
  MiniKB.Layout in 'MiniKB.Layout.pas',
  MiniKB.Profile in 'MiniKB.Profile.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TfrmMain, frmMain);
  Application.Run;
end.
