object frmMain: TfrmMain
  Left = 0
  Top = 0
  Caption = 'HIDKeyboard'
  ClientHeight = 700
  ClientWidth = 1024
  Color = clBtnFace
  Constraints.MinHeight = 520
  Constraints.MinWidth = 860
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Menu = mmMain
  Position = poScreenCenter
  Scaled = True
  OnClose = FormClose
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  PixelsPerInch = 96
  TextHeight = 15
  object splProfiles: TSplitter
    Left = 200
    Top = 0
    Width = 5
    Height = 540
    Align = alLeft
    ExplicitLeft = 200
    ExplicitTop = 0
    ExplicitHeight = 540
  end
  object splEditor: TSplitter
    Left = 759
    Top = 0
    Width = 5
    Height = 540
    Align = alRight
    ExplicitLeft = 759
    ExplicitTop = 0
    ExplicitHeight = 540
  end
  object pnlProfiles: TPanel
    Left = 0
    Top = 0
    Width = 200
    Height = 540
    Align = alLeft
    BevelOuter = bvNone
    TabOrder = 0
    object lblProfiles: TLabel
      Left = 8
      Top = 8
      Width = 52
      Height = 15
      Caption = #$D504#$B85C#$D30C#$C77C
    end
    object lstProfiles: TListBox
      Left = 8
      Top = 29
      Width = 184
      Height = 437
      Anchors = [akLeft, akTop, akRight, akBottom]
      ItemHeight = 15
      TabOrder = 0
      OnClick = lstProfilesClick
    end
    object btnNewProfile: TButton
      Left = 8
      Top = 474
      Width = 88
      Height = 25
      Anchors = [akLeft, akBottom]
      Caption = #$C0C8#$B85C' '#$B9CC#$B4E4#$AE30
      TabOrder = 1
      OnClick = btnNewProfileClick
    end
    object btnCloneProfile: TButton
      Left = 104
      Top = 474
      Width = 88
      Height = 25
      Anchors = [akLeft, akBottom]
      Caption = #$BCF5#$C81C
      TabOrder = 2
      OnClick = btnCloneProfileClick
    end
    object btnDeleteProfile: TButton
      Left = 8
      Top = 505
      Width = 88
      Height = 25
      Anchors = [akLeft, akBottom]
      Caption = #$C0AD#$C81C
      TabOrder = 3
      OnClick = btnDeleteProfileClick
    end
    object btnRenameProfile: TButton
      Left = 104
      Top = 505
      Width = 88
      Height = 25
      Anchors = [akLeft, akBottom]
      Caption = #$C774#$B984' '#$BCC0#$ACBD
      TabOrder = 4
      OnClick = btnRenameProfileClick
    end
  end
  object pnlEditor: TPanel
    Left = 764
    Top = 0
    Width = 260
    Height = 540
    Align = alRight
    BevelOuter = bvNone
    TabOrder = 2
    object lblSelected: TLabel
      Left = 8
      Top = 8
      Width = 63
      Height = 15
      Caption = #$C120#$D0DD': '#$C5C6#$C74C
    end
    object lblSteps: TLabel
      Left = 8
      Top = 129
      Width = 70
      Height = 15
      Caption = #$B9E4#$D06C#$B85C' '#$B2E8#$ACC4
    end
    object lblCodes: TLabel
      Left = 8
      Top = 312
      Width = 48
      Height = 15
      Caption = #$D0A4' '#$BAA9#$B85D
    end
    object rgActionType: TRadioGroup
      Left = 8
      Top = 29
      Width = 244
      Height = 92
      Anchors = [akLeft, akTop, akRight]
      Caption = #$C885#$B958
      ItemIndex = 0
      Items.Strings = (
        #$D0A4#$BCF4#$B4DC
        #$BA40#$D2F0#$BBF8#$B514#$C5B4
        #$B9C8#$C6B0#$C2A4)
      TabOrder = 0
      OnClick = rgActionTypeClick
    end
    object lstSteps: TListBox
      Left = 8
      Top = 150
      Width = 244
      Height = 90
      Anchors = [akLeft, akTop, akRight]
      ItemHeight = 15
      TabOrder = 1
    end
    object btnCapture: TButton
      Left = 8
      Top = 248
      Width = 118
      Height = 26
      Caption = #$D0A4' '#$B179#$C74C
      TabOrder = 2
      OnClick = btnCaptureClick
    end
    object btnAddStep: TButton
      Left = 134
      Top = 248
      Width = 118
      Height = 26
      Caption = #$B2E8#$ACC4' '#$CD94#$AC00
      TabOrder = 3
      OnClick = btnAddStepClick
    end
    object btnRemoveStep: TButton
      Left = 8
      Top = 278
      Width = 244
      Height = 26
      Anchors = [akLeft, akTop, akRight]
      Caption = #$B2E8#$ACC4' '#$C0AD#$C81C
      TabOrder = 4
      OnClick = btnRemoveStepClick
    end
    object lstCodes: TListBox
      Left = 8
      Top = 333
      Width = 244
      Height = 199
      Anchors = [akLeft, akTop, akRight, akBottom]
      ItemHeight = 15
      TabOrder = 5
      OnDblClick = lstCodesDblClick
    end
  end
  object pnlCenter: TPanel
    Left = 205
    Top = 0
    Width = 554
    Height = 540
    Align = alClient
    BevelOuter = bvNone
    TabOrder = 1
    object pnlDevice: TPanel
      Left = 0
      Top = 496
      Width = 554
      Height = 44
      Align = alBottom
      BevelOuter = bvNone
      TabOrder = 1
      object lblStatus: TLabel
        Left = 108
        Top = 14
        Width = 65
        Height = 15
        Caption = #$C5F0#$ACB0' '#$C548' '#$B428
      end
      object btnConnect: TButton
        Left = 8
        Top = 9
        Width = 90
        Height = 26
        Caption = #$C5F0#$ACB0
        TabOrder = 0
        OnClick = btnConnectClick
      end
      object chkDryRun: TCheckBox
        Left = 248
        Top = 13
        Width = 88
        Height = 17
        Caption = #$B4DC#$B77C#$C774#$B7F0
        TabOrder = 1
      end
      object btnApply: TButton
        Left = 344
        Top = 9
        Width = 90
        Height = 26
        Caption = #$C801#$C6A9
        TabOrder = 2
        OnClick = btnApplyClick
      end
      object btnFlash: TButton
        Left = 440
        Top = 9
        Width = 106
        Height = 26
        Caption = #$C7A5#$CE58#$C5D0' '#$C800#$C7A5
        Enabled = False
        TabOrder = 3
        OnClick = btnFlashClick
      end
    end
    object pnlKeypad: TPanel
      Left = 0
      Top = 0
      Width = 554
      Height = 496
      Align = alClient
      BevelOuter = bvNone
      TabOrder = 0
    end
  end
  object pnlLog: TPanel
    Left = 0
    Top = 540
    Width = 1024
    Height = 160
    Align = alBottom
    BevelOuter = bvNone
    TabOrder = 3
    object btnToggleLog: TButton
      Left = 930
      Top = 6
      Width = 86
      Height = 25
      Anchors = [akTop, akRight]
      Caption = #$B85C#$ADF8' '#$C811#$AE30
      TabOrder = 0
      OnClick = btnToggleLogClick
    end
    object memoLog: TMemo
      Left = 8
      Top = 36
      Width = 1008
      Height = 116
      Anchors = [akLeft, akTop, akRight, akBottom]
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -12
      Font.Name = 'Consolas'
      Font.Style = []
      ParentFont = False
      ReadOnly = True
      ScrollBars = ssVertical
      TabOrder = 1
    end
  end
  object mmMain: TMainMenu
    Left = 8
    Top = 663
    object mniTools: TMenuItem
      Caption = #$B3C4#$AD6C
      object mniLEDConfig: TMenuItem
        Caption = 'LED '#$C124#$C815'...'
        OnClick = mniLEDConfigClick
      end
    end
  end
end
