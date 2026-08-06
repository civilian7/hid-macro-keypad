program HIDKeyboard;

uses
  Vcl.Forms,
  Main in 'src\Main.pas' {frmMain},
  MiniKB.Types in 'src\MiniKB.Types.pas',
  MiniKB.HID in 'src\MiniKB.HID.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TfrmMain, frmMain);
  Application.Run;
end.
