object frmLEDConfig: TfrmLEDConfig
  Left = 0
  Top = 0
  BorderStyle = bsDialog
  Caption = 'LED '#$C124#$C815
  ClientHeight = 168
  ClientWidth = 220
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poScreenCenter
  Scaled = True
  PixelsPerInch = 96
  TextHeight = 15
  object rgMode: TRadioGroup
    Left = 12
    Top = 12
    Width = 196
    Height = 100
    Caption = #$BAA8#$B4DC
    ItemIndex = 0
    Items.Strings = (
      #$AEBC#$C9D0
      #$D56D#$C0C1' '#$CF1C#$C9D0
      #$C21C#$CC28' '#$C810#$B4F1)
    TabOrder = 0
  end
  object btnApplyLED: TButton
    Left = 12
    Top = 124
    Width = 90
    Height = 30
    Caption = #$C801#$C6A9
    Default = True
    TabOrder = 1
    OnClick = btnApplyLEDClick
  end
  object btnClose: TButton
    Left = 118
    Top = 124
    Width = 90
    Height = 30
    Cancel = True
    Caption = #$B2EB#$AE30
    TabOrder = 2
    OnClick = btnCloseClick
  end
end
