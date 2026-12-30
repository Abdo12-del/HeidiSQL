object frmBlocklyQueryBuilder: TfrmBlocklyQueryBuilder
  Left = 0
  Top = 0
  Caption = 'Block query builder'
  ClientHeight = 720
  ClientWidth = 1080
  Color = clBtnFace
  Constraints.MinHeight = 520
  Constraints.MinWidth = 900
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poMainFormCenter
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnShow = FormShow
  TextHeight = 15
  object pnlToolbar: TPanel
    Left = 0
    Top = 0
    Width = 1080
    Height = 78
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object lblDatabase: TLabel
      Left = 12
      Top = 15
      Width = 52
      Height = 15
      Caption = 'Database'
    end
    object comboDatabase: TComboBox
      Left = 84
      Top = 11
      Width = 240
      Height = 23
      TabOrder = 0
      OnChange = comboDatabaseChange
    end
    object btnRefresh: TButton
      Left = 336
      Top = 10
      Width = 90
      Height = 25
      Caption = 'Refresh'
      TabOrder = 1
      OnClick = btnRefreshClick
    end
    object btnReloadPage: TButton
      Left = 434
      Top = 10
      Width = 110
      Height = 25
      Caption = 'Reload page'
      TabOrder = 2
      OnClick = btnReloadPageClick
    end
    object btnSendToEditor: TButton
      Left = 84
      Top = 44
      Width = 140
      Height = 25
      Caption = 'Send to SQL editor'
      TabOrder = 3
      OnClick = btnSendToEditorClick
    end
    object btnRun: TButton
      Left = 232
      Top = 44
      Width = 70
      Height = 25
      Caption = 'Run'
      TabOrder = 4
      OnClick = btnRunClick
    end
    object btnOpenInBrowser: TButton
      Left = 310
      Top = 44
      Width = 140
      Height = 25
      Caption = 'Open in browser'
      TabOrder = 5
      OnClick = btnOpenInBrowserClick
    end
    object btnPasteClipboard: TButton
      Left = 458
      Top = 44
      Width = 180
      Height = 25
      Caption = 'Paste SQL from clipboard'
      TabOrder = 6
      OnClick = btnPasteClipboardClick
    end
  end
  object pnlStatus: TPanel
    Left = 0
    Top = 694
    Width = 1080
    Height = 26
    Align = alBottom
    BevelOuter = bvNone
    TabOrder = 1
    object lblStatus: TLabel
      Left = 12
      Top = 5
      Width = 30
      Height = 15
      Caption = 'ready'
    end
  end
  object pnlBrowser: TPanel
    Left = 0
    Top = 78
    Width = 1080
    Height = 616
    Align = alClient
    BevelOuter = bvNone
    Color = 15790320
    ParentBackground = False
    ParentColor = False
    TabOrder = 2
    object lblHint: TLabel
      AlignWithMargins = True
      Left = 16
      Top = 16
      Width = 1048
      Height = 92
      Margins.Left = 16
      Margins.Top = 16
      Margins.Right = 16
      Margins.Bottom = 0
      Align = alTop
      AutoSize = False
      Caption = 'Hint'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 5855577
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      WordWrap = True
    end
  end
end
