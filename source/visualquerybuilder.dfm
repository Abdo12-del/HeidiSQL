object frmVisualQueryBuilder: TfrmVisualQueryBuilder
  Left = 0
  Top = 0
  Caption = 'Visual query builder'
  ClientHeight = 720
  ClientWidth = 1080
  Color = clBtnFace
  Constraints.MinHeight = 560
  Constraints.MinWidth = 880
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
  object pnlCanvas: TPanel
    AlignWithMargins = True
    Left = 254
    Top = 46
    Width = 826
    Height = 414
    Margins.Left = 0
    Margins.Top = 0
    Margins.Right = 0
    Margins.Bottom = 0
    Align = alClient
    BevelOuter = bvNone
    TabOrder = 4
    object sbCanvas: TScrollBox
      Left = 0
      Top = 0
      Width = 826
      Height = 414
      Align = alClient
      BorderStyle = bsNone
      Color = 15790320
      ParentColor = False
      TabOrder = 0
      OnResize = pnlBlocksResize
      object pnlBlocks: TPanel
        Left = 0
        Top = 0
        Width = 826
        Height = 420
        BevelOuter = bvNone
        ParentBackground = False
        ParentColor = False
        Color = 15790320
        TabOrder = 0
      end
    end
  end
  object pnlToolbar: TPanel
    Left = 0
    Top = 0
    Width = 1080
    Height = 46
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object lblDatabase: TLabel
      Left = 12
      Top = 16
      Width = 54
      Height = 15
      Caption = 'Database:'
    end
    object lblDragHint: TLabel
      Left = 314
      Top = 16
      Width = 411
      Height = 15
      Anchors = [akLeft, akTop, akRight]
      Caption = 'Drag a table or a column from the left into a block.'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 7039851
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
    object comboDatabase: TComboBox
      Left = 90
      Top = 12
      Width = 212
      Height = 23
      Style = csDropDownList
      TabOrder = 0
      OnChange = comboDatabaseChange
    end
    object btnClear: TButton
      Left = 752
      Top = 10
      Width = 84
      Height = 27
      Anchors = [akTop, akRight]
      Caption = 'Clear all'
      TabOrder = 1
      OnClick = btnClearClick
    end
    object btnCopySQL: TButton
      Left = 844
      Top = 10
      Width = 96
      Height = 27
      Anchors = [akTop, akRight]
      Caption = 'Copy SQL'
      TabOrder = 2
      OnClick = btnCopySQLClick
    end
    object btnSendToEditor: TButton
      Left = 708
      Top = 10
      Width = 128
      Height = 27
      Anchors = [akTop, akRight]
      Caption = 'Open in SQL tab'
      TabOrder = 4
      OnClick = btnSendToEditorClick
    end
    object btnRun: TButton
      Left = 948
      Top = 10
      Width = 120
      Height = 27
      Anchors = [akTop, akRight]
      Caption = ' Run query'
      Default = True
      TabOrder = 3
      OnClick = btnRunClick
    end
  end
  object pnlCategories: TPanel
    Left = 0
    Top = 46
    Width = 96
    Height = 414
    Align = alLeft
    BevelOuter = bvNone
    Color = 15790320
    ParentBackground = False
    TabOrder = 5
  end
  object pnlLeft: TPanel
    Left = 96
    Top = 46
    Width = 250
    Height = 414
    Align = alLeft
    BevelOuter = bvNone
    TabOrder = 1
    object lblTables: TLabel
      Left = 12
      Top = 10
      Width = 38
      Height = 15
      Caption = 'Tables'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object lblTemplates: TLabel
      Left = 12
      Top = 10
      Width = 60
      Height = 15
      Caption = 'Blocks'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
      Visible = False
    end
    object lblColumns: TLabel
      Left = 12
      Top = 268
      Width = 51
      Height = 15
      Caption = 'Columns'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object editSearch: TEdit
      Left = 12
      Top = 32
      Width = 226
      Height = 23
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 0
      TextHint = 'Search table ...'
      OnChange = editSearchChange
    end
    object lbTables: TListBox
      Left = 12
      Top = 62
      Width = 226
      Height = 190
      Anchors = [akLeft, akTop, akRight]
      ItemHeight = 18
      Sorted = True
      TabOrder = 1
      OnClick = lbTablesClick
      OnDblClick = lbTablesDblClick
      OnMouseDown = ListBoxMouseDown
    end
    object lbColumns: TListBox
      Left = 12
      Top = 290
      Width = 226
      Height = 114
      Anchors = [akLeft, akTop, akRight, akBottom]
      ItemHeight = 18
      TabOrder = 2
      OnDblClick = lbColumnsDblClick
      OnMouseDown = ListBoxMouseDown
    end
    object lbTemplates: TListBox
      Left = 12
      Top = 32
      Width = 226
      Height = 372
      Anchors = [akLeft, akTop, akRight, akBottom]
      ItemHeight = 18
      TabOrder = 3
      Visible = False
      OnDblClick = lbTemplatesDblClick
      OnMouseDown = ListBoxMouseDown
    end
  end
  object SplitterLeft: TSplitter
    Left = 250
    Top = 46
    Width = 4
    Height = 414
    Align = alLeft
  end
  object pnlBottom: TPanel
    Left = 0
    Top = 460
    Width = 1080
    Height = 260
    Align = alBottom
    BevelOuter = bvNone
    TabOrder = 3
    object pcBottom: TPageControl
      Left = 0
      Top = 0
      Width = 1080
      Height = 260
      ActivePage = tabSQL
      Align = alClient
      TabOrder = 0
      object tabSQL: TTabSheet
        Caption = 'Generated SQL'
        object SynMemoSQL: TSynMemo
          Left = 0
          Top = 0
          Width = 1072
          Height = 230
          Align = alClient
          Font.Charset = DEFAULT_CHARSET
          Font.Color = clWindowText
          Font.Height = -13
          Font.Name = 'Courier New'
          Font.Style = []
          TabOrder = 0
          Gutter.Font.Charset = DEFAULT_CHARSET
          Gutter.Font.Color = clWindowText
          Gutter.Font.Height = -11
          Gutter.Font.Name = 'Courier New'
          Gutter.Font.Style = []
          Gutter.Visible = False
          ReadOnly = True
          RightEdge = 0
          ScrollBars = ssBoth
          WordWrap = False
          FontSmoothing = fsmNone
        end
      end
      object tabResults: TTabSheet
        Caption = 'Results'
        ImageIndex = 1
        object gridResults: TStringGrid
          Left = 0
          Top = 26
          Width = 1072
          Height = 204
          Align = alClient
          ColCount = 2
          DefaultRowHeight = 22
          FixedCols = 0
          RowCount = 2
          Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goRowSelect, goRangeSelect]
          TabOrder = 0
          OnSelectCell = gridResultsSelectCell
        end
        object pnlResultInfo: TPanel
          Left = 0
          Top = 0
          Width = 1072
          Height = 26
          Align = alTop
          BevelOuter = bvNone
          TabOrder = 1
          object lblResultInfo: TLabel
            Left = 8
            Top = 5
            Width = 340
            Height = 15
            Caption = 'No query executed yet.'
          end
        end
      end
    end
  end
end
