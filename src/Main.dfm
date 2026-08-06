object frmMain: TfrmMain
  Left = 0
  Top = 0
  Caption = 'MiniKB HID #$C5F0#$ACB0'
  ClientHeight = 360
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
    Top = 51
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
  object memoLog: TMemo
    Left = 16
    Top = 80
    Width = 488
    Height = 264
    ReadOnly = True
    ScrollBars = ssVertical
    TabOrder = 2
  end
end
