object frmMain: TfrmMain
  Left = 0
  Top = 0
  Caption = 'MiniKB HID #$C5F0#$ACB0'
  ClientHeight = 392
  ClientWidth = 520
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OldCreateOrder = False
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  PixelsPerInch = 96
  TextHeight = 15
  object lblStatus: TLabel
    Left = 16
    Top = 83
    Width = 65
    Height = 15
    Caption = '#$C5F0#$ACB0 #$C548 #$B428'
  end
  object btnConnect: TButton
    Left = 16
    Top = 16
    Width = 97
    Height = 25
    Caption = '#$C5F0#$ACB0'
    TabOrder = 0
    OnClick = btnConnectClick
  end
  object btnDryRun: TButton
    Left = 120
    Top = 16
    Width = 97
    Height = 25
    Caption = '#$B4DC#$B77C#$C774#$B7F0'
    TabOrder = 1
    OnClick = btnDryRunClick
  end
  object btnApply: TButton
    Left = 224
    Top = 16
    Width = 97
    Height = 25
    Caption = '#$C801#$C6A9'
    TabOrder = 2
    OnClick = btnApplyClick
  end
  object btnFlash: TButton
    Left = 328
    Top = 16
    Width = 97
    Height = 25
    Caption = '#$C7A5#$CE58#$C5D0 #$C800#$C7A5'
    Enabled = False
    TabOrder = 3
    OnClick = btnFlashClick
  end
  object chkDryRun: TCheckBox
    Left = 16
    Top = 48
    Width = 97
    Height = 17
    Caption = '#$B4DC#$B77C#$C774#$B7F0'
    TabOrder = 4
  end
  object btnProbe: TButton
    Left = 120
    Top = 48
    Width = 305
    Height = 25
    Caption = '#$C2E4#$CE21#$C6A9: #$D0A4 1~6 #$C5D0 F13~F18'
    TabOrder = 5
    OnClick = btnProbeClick
  end
  object memoLog: TMemo
    Left = 16
    Top = 112
    Width = 488
    Height = 264
    ReadOnly = True
    ScrollBars = ssVertical
    TabOrder = 6
  end
end
