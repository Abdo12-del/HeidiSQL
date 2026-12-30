unit visualquerybuilder;

// Visual query builder: a drag & drop block based query editor.
// Tables and columns are dragged from the left panel into SQL blocks (SELECT,
// FROM, JOIN, WHERE, GROUP BY, ORDER BY, LIMIT). The blocks are translated into
// a real SQL statement which is previewed live and can be executed in place.

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Classes, System.UITypes,
  System.Generics.Collections, System.Math, System.StrUtils, System.Types,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, Vcl.ExtCtrls,
  Vcl.ComCtrls, Vcl.Grids, Vcl.Clipbrd,
  SynEdit, SynMemo, extra_controls, dbconnection, gnugettext;

const
  // Posted after a block changed, so the control which triggered the change can
  // finish its event handling before it gets destroyed by the re-render.
  WM_VQB_RENDER = WM_APP + 137;

type
  TVQBBlockKind = (vbkSelect, vbkFrom, vbkJoin, vbkWhere, vbkGroupBy, vbkOrderBy, vbkLimit);

  // Categories of the palette, laid out like the Scratch category bar.
  // vqcTables shows the tables and their columns, every other category shows
  // ready-made block templates which can be dragged onto the workspace.
  TVQBCategory = (vqcTables, vqcConditions, vqcJoin, vqcSort, vqcGroup, vqcMath, vqcLimit);

  // A draggable palette entry (a block template)
  TVQBTemplateDef = class
  public
    Category: TVQBCategory;
    Caption, Operator, Aggregate, Direction, JoinType: String;
    LimitValue: Int64;
  end;

  // A rounded Scratch-like block. Paints its own coloured header band, so no
  // extra child window is needed for the block title.
  TVQBCard = class(TPanel)
  private
    FTitle: String;
    FAccent: TColor;
    procedure SetTitle(const Value: String);
    procedure SetAccent(Value: TColor);
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent; const ATitle: String; AAccent: TColor); reintroduce;
    property Title: String read FTitle write SetTitle;
    property Accent: TColor read FAccent write SetAccent;
  end;

  // A coloured button of the category bar on the left side
  TVQBCategoryButton = class(TPanel)
  private
    FCategory: TVQBCategory;
    FAccent: TColor;
    FSelected: Boolean;
    procedure SetSelected(const Value: Boolean);
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent; ACategory: TVQBCategory;
      const ACaption: String; AAccent: TColor); reintroduce;
    property Category: TVQBCategory read FCategory;
    property Selected: Boolean read FSelected write SetSelected;
  end;

  // A table (or view) which is part of the query
  TVQBTable = class
  public
    Obj: TDBObject;
  end;

  // One entry in the SELECT list
  TVQBField = class
  public
    Obj: TDBObject;
    ColumnName, Aggregate, Alias: String;
  end;

  // One JOIN block entry
  TVQBJoin = class
  public
    JoinType, LeftColumn, RightColumn: String;
    Obj: TDBObject;      // table which gets joined
    LeftObj: TDBObject;  // table on the left side of "ON .. = .."
  end;

  // One WHERE condition
  TVQBCondition = class
  public
    Conjunction, Operator, Value: String;
    Obj: TDBObject;
    ColumnName: String;
  end;

  // One GROUP BY or ORDER BY entry
  TVQBSort = class
  public
    Obj: TDBObject;
    ColumnName, Direction: String;
  end;

  // Item payload of the column combo boxes
  TVQBColumnChoice = class
  public
    Obj: TDBObject;
    ColumnName: String;
  end;

  TfrmVisualQueryBuilder = class(TExtForm)
    pnlCanvas: TPanel;
    sbCanvas: TScrollBox;
    pnlBlocks: TPanel;
    pnlToolbar: TPanel;
    lblDatabase: TLabel;
    lblDragHint: TLabel;
    comboDatabase: TComboBox;
    btnClear: TButton;
    btnCopySQL: TButton;
    btnSendToEditor: TButton;
    btnRun: TButton;
    pnlCategories: TPanel;
    pnlLeft: TPanel;
    lblTemplates: TLabel;
    lbTemplates: TListBox;
    lblTables: TLabel;
    lblColumns: TLabel;
    editSearch: TEdit;
    lbTables: TListBox;
    lbColumns: TListBox;
    SplitterLeft: TSplitter;
    pnlBottom: TPanel;
    pcBottom: TPageControl;
    tabSQL: TTabSheet;
    SynMemoSQL: TSynMemo;
    tabResults: TTabSheet;
    gridResults: TStringGrid;
    pnlResultInfo: TPanel;
    lblResultInfo: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure comboDatabaseChange(Sender: TObject);
    procedure editSearchChange(Sender: TObject);
    procedure lbTablesClick(Sender: TObject);
    procedure lbTablesDblClick(Sender: TObject);
    procedure lbColumnsDblClick(Sender: TObject);
    procedure lbTemplatesDblClick(Sender: TObject);
    procedure btnSendToEditorClick(Sender: TObject);
    procedure ListBoxMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure pnlBlocksResize(Sender: TObject);
    procedure btnRunClick(Sender: TObject);
    procedure btnCopySQLClick(Sender: TObject);
    procedure btnClearClick(Sender: TObject);
    procedure gridResultsSelectCell(Sender: TObject; ACol, ARow: Integer;
      var CanSelect: Boolean);
  private
    procedure WMVQBRender(var Msg: TMessage); message WM_VQB_RENDER;
    FConnection: TDBConnection;
    FTables: TObjectList<TVQBTable>;
    FFields: TObjectList<TVQBField>;
    FJoins: TObjectList<TVQBJoin>;
    FConditions: TObjectList<TVQBCondition>;
    FGroups: TObjectList<TVQBSort>;
    FSorts: TObjectList<TVQBSort>;
    FChoices: TObjectList<TVQBColumnChoice>;
    FCards: TObjectList<TPanel>;
    FColumnsCache: TDictionary<String, TStringList>;
    FLimit: Int64;
    FUpdating: Boolean;
    FLastBlockWidth: Integer;
    FSelectedColumnTable: TDBObject;
    FCategoryButtons: TObjectList<TVQBCategoryButton>;
    FTemplateDefs: TObjectList<TVQBTemplateDef>;
    FCurrentCategory: TVQBCategory;
    // Palette / categories
    procedure BuildCategoryBar;
    procedure ShowCategory(Cat: TVQBCategory);
    procedure CategoryButtonClick(Sender: TObject);
    procedure UpdateCategoryButtons;
    procedure FillTemplates(Cat: TVQBCategory);
    procedure AddTemplateDef(Cat: TVQBCategory; const ACaption: String;
      const AOperator: String; const AAggregate: String; const ADirection: String;
      ALimitValue: Int64; const AJoinType: String);
    procedure ApplyTemplate(Def: TVQBTemplateDef);
    procedure HandleTemplateDrop;
    function FirstQueryTable: TDBObject;
    // Data access helpers
    procedure PopulateDatabases;
    procedure RefreshTables;
    procedure RefreshColumns;
    function SelectedTable: TDBObject;
    function SelectedColumnName: String;
    function GetColumns(Obj: TDBObject): TStringList;
    function FirstColumnOf(Obj: TDBObject): String;
    // Model manipulation
    procedure AddBaseTable(Obj: TDBObject);
    procedure EnsureTableInQuery(Obj: TDBObject);
    function FindTableInQuery(const TableName: String): TDBObject;
    function TableIsInQuery(Obj: TDBObject): Boolean;
    function ExistingQueryTables: TArray<TDBObject>;
    procedure AddField(Obj: TDBObject; const Col: String);
    procedure AddAllFields(Obj: TDBObject);
    procedure AddJoinFor(Obj: TDBObject);
    procedure AddConditionFor(Obj: TDBObject; const Col: String);
    procedure AddGroupFor(Obj: TDBObject; const Col: String);
    procedure AddSortFor(Obj: TDBObject; const Col: String);
    procedure RemoveObjectRefs(Obj: TDBObject);
    procedure ClearModel;
    // Drag & drop
    procedure AttachDrag(AControl: TControl);
    procedure CanvasDragOver(Sender: TObject; Source: TObject; X, Y: Integer;
      State: TDragState; var Accept: Boolean);
    procedure CanvasDragDrop(Sender: TObject; Source: TObject; X, Y: Integer);
    function KindOfSender(Sender: TObject): Integer;
    procedure HandleTableDrop(Kind: Integer);
    procedure HandleColumnDrop(Kind: Integer);
    // Block rendering
    procedure RequestRender;
    procedure RenderBlocks;
    function CreateCard(Kind: TVQBBlockKind; const ATitle: String): TPanel;
    procedure BuildSelectCard;
    procedure BuildFromCard;
    procedure BuildJoinCard;
    procedure BuildWhereCard;
    procedure BuildGroupCard;
    procedure BuildOrderCard;
    procedure BuildLimitCard;
    procedure LayoutCards;
    function MakeLabel(AParent: TWinControl; ALeft, ATop, AWidth: Integer;
      const ACaption: String; AColor: TColor): TLabel;
    function MakeCombo(AParent: TWinControl; ALeft, ATop, AWidth: Integer;
      const AItems: array of String): TComboBox;
    function MakeEdit(AParent: TWinControl; ALeft, ATop, AWidth: Integer): TEdit;
    function MakeButton(AParent: TWinControl; ALeft, ATop, AWidth: Integer;
      const ACaption: String): TButton;
    procedure FillColumnCombo(CB: TComboBox; SelectedObj: TDBObject;
      const SelectedColumn: String);
    procedure AddColumnsToCombo(CB: TComboBox; Obj: TDBObject);
    // Row event handlers
    procedure btnCardAddClick(Sender: TObject);
    procedure btnRemoveFieldClick(Sender: TObject);
    procedure btnRemoveTableClick(Sender: TObject);
    procedure btnRemoveJoinClick(Sender: TObject);
    procedure btnRemoveConditionClick(Sender: TObject);
    procedure btnRemoveGroupClick(Sender: TObject);
    procedure btnRemoveSortClick(Sender: TObject);
    procedure btnSortUpClick(Sender: TObject);
    procedure btnSortDownClick(Sender: TObject);
    procedure FieldComboChange(Sender: TObject);
    procedure FieldEditChange(Sender: TObject);
    procedure ConditionComboChange(Sender: TObject);
    procedure ConditionEditChange(Sender: TObject);
    procedure SortComboChange(Sender: TObject);
    procedure JoinComboChange(Sender: TObject);
    procedure LimitEditChange(Sender: TObject);
    // SQL generation
    function BuildSQL: String;
    procedure UpdateSQLPreview;
    function QualifiedColumn(Obj: TDBObject; const Col: String): String;
    function FormatValue(Conn: TDBConnection; const AValue, AOperator: String): String;
  public
    property Connection: TDBConnection read FConnection write FConnection;
  end;

function BlockColor(Kind: TVQBBlockKind): TColor;
function IsNumericText(const S: String): Boolean;
function LooksLikeSQLExpression(const S: String): Boolean;

implementation

{$R *.dfm}

uses
  main, apphelpers;


const
  VQB_BG = $00F0F0F0;      // workspace background
  VQB_SHADOW = $00DCDCDC;  // card drop shadow
  VQB_BORDER = $00CFCFCF;  // card outline
  VQB_HEADER = 30;         // height of a card header band


function BlockColor(Kind: TVQBBlockKind): TColor;
begin
  case Kind of
    vbkSelect:  Result := RGB(255, 102, 128);
    vbkFrom:    Result := RGB(76, 151, 255);
    vbkJoin:    Result := RGB(153, 102, 255);
    vbkWhere:   Result := RGB(255, 171, 25);
    vbkGroupBy: Result := RGB(89, 192, 89);
    vbkOrderBy: Result := RGB(207, 99, 207);
    vbkLimit:   Result := RGB(15, 189, 140);
  else
    Result := clGray;
  end;
end;


function CategoryColor(Cat: TVQBCategory): TColor;
begin
  case Cat of
    vqcTables:     Result := RGB(76, 151, 255);
    vqcConditions: Result := RGB(255, 171, 25);
    vqcJoin:       Result := RGB(153, 102, 255);
    vqcSort:       Result := RGB(207, 99, 207);
    vqcGroup:      Result := RGB(89, 192, 89);
    vqcMath:       Result := RGB(255, 102, 128);
    vqcLimit:      Result := RGB(15, 189, 140);
  else
    Result := clGray;
  end;
end;


function CategoryCaption(Cat: TVQBCategory): String;
begin
  case Cat of
    vqcTables:     Result := _('Tables');
    vqcConditions: Result := _('When');
    vqcJoin:       Result := _('Join');
    vqcSort:       Result := _('Sort');
    vqcGroup:      Result := _('Group');
    vqcMath:       Result := _('Maths');
    vqcLimit:      Result := _('Limit');
  else
    Result := '';
  end;
end;


{ TVQBCard }

constructor TVQBCard.Create(AOwner: TComponent; const ATitle: String; AAccent: TColor);
begin
  inherited Create(AOwner);
  FTitle := ATitle;
  FAccent := AAccent;
  BevelOuter := bvNone;
  StyleElements := [];
  ParentBackground := False;
  Color := VQB_BG;
  DoubleBuffered := True;
  Ctl3D := False;
end;


procedure TVQBCard.SetTitle(const Value: String);
begin
  if FTitle <> Value then begin
    FTitle := Value;
    Invalidate;
  end;
end;


procedure TVQBCard.SetAccent(Value: TColor);
begin
  if FAccent <> Value then begin
    FAccent := Value;
    Invalidate;
  end;
end;


procedure TVQBCard.Paint;
var
  R: TRect;
begin
  // Workspace background, so the rounded corners blend in
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := VQB_BG;
  Canvas.FillRect(ClientRect);

  // Soft drop shadow
  Canvas.Pen.Style := psClear;
  Canvas.Brush.Color := VQB_SHADOW;
  Canvas.RoundRect(Rect(3, 5, Width - 1, Height - 1), 10, 10);

  // Card body
  Canvas.Brush.Color := clWhite;
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Color := VQB_BORDER;
  Canvas.RoundRect(Rect(0, 0, Width - 4, Height - 4), 10, 10);

  // Coloured header band with square bottom corners
  Canvas.Pen.Style := psClear;
  Canvas.Brush.Color := FAccent;
  Canvas.RoundRect(Rect(0, 0, Width - 4, VQB_HEADER + 10), 10, 10);
  Canvas.FillRect(Rect(0, VQB_HEADER - 10, Width - 4, VQB_HEADER));

  // Title
  Canvas.Brush.Style := bsClear;
  Canvas.Font.Assign(Font);
  Canvas.Font.Style := [fsBold];
  Canvas.Font.Color := clWhite;
  Canvas.TextOut(12, (VQB_HEADER - Canvas.TextHeight('Wg')) div 2, FTitle);
  Canvas.Brush.Style := bsSolid;
end;


{ TVQBCategoryButton }

constructor TVQBCategoryButton.Create(AOwner: TComponent; ACategory: TVQBCategory;
  const ACaption: String; AAccent: TColor);
begin
  inherited Create(AOwner);
  FCategory := ACategory;
  FAccent := AAccent;
  FSelected := False;
  Caption := ACaption;
  BevelOuter := bvNone;
  StyleElements := [];
  ParentBackground := False;
  Color := VQB_BG;
  Height := 46;
  Cursor := crHandPoint;
  DoubleBuffered := True;
  Ctl3D := False;
end;


procedure TVQBCategoryButton.SetSelected(const Value: Boolean);
begin
  if FSelected <> Value then begin
    FSelected := Value;
    Invalidate;
  end;
end;


procedure TVQBCategoryButton.Paint;
var
  R: TRect;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := VQB_BG;
  Canvas.FillRect(ClientRect);

  Canvas.Pen.Style := psClear;
  Canvas.Brush.Color := FAccent;
  Canvas.RoundRect(Rect(4, 4, Width - 4, Height - 4), 9, 9);

  if FSelected then begin
    Canvas.Brush.Color := clWhite;
    Canvas.RoundRect(Rect(7, 10, 12, Height - 10), 3, 3);
  end;

  Canvas.Brush.Style := bsClear;
  Canvas.Font.Assign(Font);
  Canvas.Font.Style := [fsBold];
  Canvas.Font.Color := clWhite;
  R := Rect(10, 4, Width - 6, Height - 4);
  DrawText(Canvas.Handle, PChar(Caption), -1, R,
    DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX);
  Canvas.Brush.Style := bsSolid;
end;


function IsNumericText(const S: String): Boolean;
var
  i: Integer;
  Dots: Integer;
begin
  Result := S <> '';
  Dots := 0;
  for i := 1 to Length(S) do begin
    case S[i] of
      '0'..'9': ;
      '.', ',':
        Inc(Dots);
      '-', '+':
        if i > 1 then Exit(False);
    else
      Exit(False);
    end;
  end;
  Result := Dots <= 1;
end;


function LooksLikeSQLExpression(const S: String): Boolean;
begin
  // Detect function calls or already quoted literals which must not be escaped
  Result := False;
  if S = '' then Exit;
  if (S[1] = '''') or (S[1] = '"') then Exit(True);
  if (S[1] = '(') and (S[Length(S)] = ')') then Exit(True);
  if (Pos('(', S) > 1) and (S[Length(S)] = ')') then Exit(True);
end;


{ TfrmVisualQueryBuilder }

procedure TfrmVisualQueryBuilder.FormCreate(Sender: TObject);
begin
  HasSizeGrip := True;
  DoubleBuffered := True;
  pnlBlocks.DoubleBuffered := True;
  pcBottom.DoubleBuffered := True;

  FTables := TObjectList<TVQBTable>.Create(True);
  FFields := TObjectList<TVQBField>.Create(True);
  FJoins := TObjectList<TVQBJoin>.Create(True);
  FConditions := TObjectList<TVQBCondition>.Create(True);
  FGroups := TObjectList<TVQBSort>.Create(True);
  FSorts := TObjectList<TVQBSort>.Create(True);
  FChoices := TObjectList<TVQBColumnChoice>.Create(True);
  FCards := TObjectList<TPanel>.Create(False);
  FColumnsCache := TDictionary<String, TStringList>.Create;
  FCategoryButtons := TObjectList<TVQBCategoryButton>.Create(False);
  FTemplateDefs := TObjectList<TVQBTemplateDef>.Create(True);

  FLimit := 0;
  FSelectedColumnTable := nil;
  FConnection := MainForm.ActiveConnection;

  AttachDrag(pnlBlocks);
  AttachDrag(sbCanvas);

  BuildCategoryBar;
  ShowCategory(vqcTables);
end;


procedure TfrmVisualQueryBuilder.FormDestroy(Sender: TObject);
var
  Cols: TStringList;
begin
  for Cols in FColumnsCache.Values do
    Cols.Free;
  FColumnsCache.Free;
  FCards.Free;
  FChoices.Free;
  FTemplateDefs.Free;
  FCategoryButtons.Free;
  FSorts.Free;
  FGroups.Free;
  FConditions.Free;
  FJoins.Free;
  FFields.Free;
  FTables.Free;
end;


procedure TfrmVisualQueryBuilder.FormShow(Sender: TObject);
begin
  if FConnection = nil then begin
    ErrorDialog(_('No active connection. Please open a session first.'));
    PostMessage(Handle, WM_CLOSE, 0, 0);
    Exit;
  end;
  lblDragHint.Caption := f_('Connected to %s - drag a table or column into a block below.',
    [FConnection.Parameters.NetTypeName(False)]);
  PopulateDatabases;
end;


procedure TfrmVisualQueryBuilder.PopulateDatabases;
var
  Databases: TStringList;
  i, Wanted: Integer;
begin
  Databases := FConnection.AllDatabases;
  if Databases = nil then Exit;
  FUpdating := True;
  try
    comboDatabase.Items.BeginUpdate;
    try
      comboDatabase.Items.Clear;
      for i := 0 to Databases.Count - 1 do
        comboDatabase.Items.Add(Databases[i]);
    finally
      comboDatabase.Items.EndUpdate;
    end;
    if comboDatabase.Items.Count = 0 then begin
      comboDatabase.ItemIndex := -1;
      Exit;
    end;
    Wanted := comboDatabase.Items.IndexOf(FConnection.Database);
    if Wanted < 0 then
      Wanted := 0;
    comboDatabase.ItemIndex := Wanted;
  finally
    FUpdating := False;
  end;
  RefreshTables;
  RenderBlocks;
end;


procedure TfrmVisualQueryBuilder.RefreshTables;
var
  Objects: TDBObjectList;
  Obj: TDBObject;
  Filter: String;
begin
  lbTables.Items.BeginUpdate;
  try
    lbTables.Items.Clear;
    if FConnection = nil then Exit;
    if comboDatabase.ItemIndex < 0 then Exit;
    Filter := Trim(editSearch.Text);
    Objects := FConnection.GetDBObjects(comboDatabase.Text);
    if Objects = nil then Exit;
    for Obj in Objects do begin
      if not (Obj.NodeType in [lntTable, lntView]) then Continue;
      if (Filter <> '') and (Pos(UpperCase(Filter), UpperCase(Obj.Name)) = 0) then Continue;
      lbTables.Items.AddObject(Obj.Name, Obj);
    end;
  finally
    lbTables.Items.EndUpdate;
  end;
end;


procedure TfrmVisualQueryBuilder.RefreshColumns;
var
  Obj: TDBObject;
  Cols: TStringList;
  i: Integer;
begin
  lbColumns.Items.BeginUpdate;
  try
    lbColumns.Items.Clear;
    Obj := SelectedTable;
    FSelectedColumnTable := Obj;
    if Obj = nil then Exit;
    Cols := GetColumns(Obj);
    if Cols <> nil then
      for i := 0 to Cols.Count - 1 do
        lbColumns.Items.Add(Cols[i]);
  finally
    lbColumns.Items.EndUpdate;
  end;
end;


{ ------------------------------------------------------------------ }
{ Category bar and palette templates                                }
{ ------------------------------------------------------------------ }

procedure TfrmVisualQueryBuilder.BuildCategoryBar;
var
  Cat: TVQBCategory;
  Btn: TVQBCategoryButton;
  y: Integer;
begin
  y := 10;
  for Cat := Low(TVQBCategory) to High(TVQBCategory) do begin
    Btn := TVQBCategoryButton.Create(Self, Cat, CategoryCaption(Cat), CategoryColor(Cat));
    Btn.Parent := pnlCategories;
    Btn.SetBounds(8, y, Max(60, pnlCategories.ClientWidth - 16), 46);
    Btn.OnClick := CategoryButtonClick;
    Btn.ShowHint := True;
    Btn.Hint := CategoryCaption(Cat);
    FCategoryButtons.Add(Btn);
    Inc(y, 52);
  end;
end;


procedure TfrmVisualQueryBuilder.CategoryButtonClick(Sender: TObject);
begin
  if Sender is TVQBCategoryButton then
    ShowCategory(TVQBCategoryButton(Sender).Category);
end;


procedure TfrmVisualQueryBuilder.UpdateCategoryButtons;
var
  Btn: TVQBCategoryButton;
begin
  for Btn in FCategoryButtons do
    Btn.Selected := Btn.Category = FCurrentCategory;
end;


procedure TfrmVisualQueryBuilder.ShowCategory(Cat: TVQBCategory);
var
  ShowTables, ShowTemplates: Boolean;
begin
  FCurrentCategory := Cat;
  UpdateCategoryButtons;

  ShowTables := Cat in [vqcTables, vqcJoin];
  ShowTemplates := not ShowTables;

  lblTables.Visible := ShowTables;
  editSearch.Visible := ShowTables;
  lbTables.Visible := ShowTables;
  lblColumns.Visible := Cat = vqcTables;
  lbColumns.Visible := Cat = vqcTables;
  lblTemplates.Visible := ShowTemplates;
  lbTemplates.Visible := ShowTemplates;

  if ShowTemplates then begin
    lblTemplates.Caption := CategoryCaption(Cat);
    FillTemplates(Cat);
  end else begin
    if Cat = vqcJoin then
      lblTables.Caption := _('Drag a table onto JOIN')
    else
      lblTables.Caption := _('Tables');
    if FConnection <> nil then
      RefreshTables;
  end;
end;


procedure TfrmVisualQueryBuilder.AddTemplateDef(Cat: TVQBCategory; const ACaption: String;
  const AOperator: String; const AAggregate: String; const ADirection: String;
  ALimitValue: Int64; const AJoinType: String);
var
  Def: TVQBTemplateDef;
begin
  Def := TVQBTemplateDef.Create;
  Def.Category := Cat;
  Def.Caption := ACaption;
  Def.Operator := AOperator;
  Def.Aggregate := AAggregate;
  Def.Direction := ADirection;
  Def.LimitValue := ALimitValue;
  Def.JoinType := AJoinType;
  FTemplateDefs.Add(Def);
  lbTemplates.Items.AddObject(ACaption, Def);
end;


procedure TfrmVisualQueryBuilder.FillTemplates(Cat: TVQBCategory);
begin
  lbTemplates.Items.BeginUpdate;
  try
    lbTemplates.Items.Clear;
    FTemplateDefs.Clear;
    case Cat of
      vqcConditions: begin
        AddTemplateDef(Cat, _('is equal to  ( = )'), '=', '', '', 0, '');
        AddTemplateDef(Cat, _('is not equal to  ( <> )'), '<>', '', '', 0, '');
        AddTemplateDef(Cat, _('is greater than  ( > )'), '>', '', '', 0, '');
        AddTemplateDef(Cat, _('is greater or equal  ( >= )'), '>=', '', '', 0, '');
        AddTemplateDef(Cat, _('is less than  ( < )'), '<', '', '', 0, '');
        AddTemplateDef(Cat, _('is less or equal  ( <= )'), '<=', '', '', 0, '');
        AddTemplateDef(Cat, _('contains  ( LIKE )'), 'LIKE', '', '', 0, '');
        AddTemplateDef(Cat, _('is one of  ( IN )'), 'IN', '', '', 0, '');
        AddTemplateDef(Cat, _('is between  ( BETWEEN )'), 'BETWEEN', '', '', 0, '');
        AddTemplateDef(Cat, _('is empty  ( IS NULL )'), 'IS NULL', '', '', 0, '');
        AddTemplateDef(Cat, _('is not empty  ( IS NOT NULL )'), 'IS NOT NULL', '', '', 0, '');
      end;
      vqcSort: begin
        AddTemplateDef(Cat, _('sort ascending  ( A to Z )'), '', '', 'ASC', 0, '');
        AddTemplateDef(Cat, _('sort descending  ( Z to A )'), '', '', 'DESC', 0, '');
      end;
      vqcGroup: begin
        AddTemplateDef(Cat, _('group by the first column'), '', '', '', 0, '');
      end;
      vqcMath: begin
        AddTemplateDef(Cat, _('count  ( COUNT )'), '', 'COUNT', '', 0, '');
        AddTemplateDef(Cat, _('sum  ( SUM )'), '', 'SUM', '', 0, '');
        AddTemplateDef(Cat, _('average  ( AVG )'), '', 'AVG', '', 0, '');
        AddTemplateDef(Cat, _('smallest  ( MIN )'), '', 'MIN', '', 0, '');
        AddTemplateDef(Cat, _('largest  ( MAX )'), '', 'MAX', '', 0, '');
      end;
      vqcLimit: begin
        AddTemplateDef(Cat, _('show the first 10 rows'), '', '', '', 10, '');
        AddTemplateDef(Cat, _('show the first 100 rows'), '', '', '', 100, '');
        AddTemplateDef(Cat, _('show the first 1000 rows'), '', '', '', 1000, '');
        AddTemplateDef(Cat, _('show all rows'), '', '', '', 0, '');
      end;
    end;
  finally
    lbTemplates.Items.EndUpdate;
  end;
end;


function TfrmVisualQueryBuilder.FirstQueryTable: TDBObject;
begin
  Result := nil;
  if FTables.Count > 0 then
    Result := FTables[0].Obj
  else if FJoins.Count > 0 then
    Result := FJoins[0].Obj;
end;


procedure TfrmVisualQueryBuilder.ApplyTemplate(Def: TVQBTemplateDef);
var
  Base: TDBObject;
  Col: String;
  F: TVQBField;
begin
  if Def = nil then Exit;

  if Def.Category = vqcLimit then begin
    FLimit := Def.LimitValue;
    RequestRender;
    Exit;
  end;

  if Def.Category = vqcJoin then begin
    if SelectedTable <> nil then
      AddJoinFor(SelectedTable);
    RequestRender;
    Exit;
  end;

  Base := SelectedTable;
  if Base = nil then
    Base := FirstQueryTable;
  if Base = nil then begin
    ErrorDialog(_('Please drop a table into the FROM block first.'));
    Exit;
  end;

  EnsureTableInQuery(Base);
  Col := FirstColumnOf(Base);

  case Def.Category of
    vqcConditions: begin
      if Col = '' then Exit;
      AddConditionFor(Base, Col);
      if FConditions.Count > 0 then
        FConditions.Last.Operator := Def.Operator;
    end;
    vqcSort: begin
      if Col = '' then Exit;
      AddSortFor(Base, Col);
      if (FSorts.Count > 0) and (Def.Direction <> '') then
        FSorts.Last.Direction := Def.Direction;
    end;
    vqcGroup: begin
      if Col = '' then Exit;
      AddGroupFor(Base, Col);
    end;
    vqcMath: begin
      F := TVQBField.Create;
      F.Obj := Base;
      if Col <> '' then
        F.ColumnName := Col
      else
        F.ColumnName := '*';
      F.Aggregate := Def.Aggregate;
      FFields.Add(F);
    end;
  end;
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.HandleTemplateDrop;
begin
  if (lbTemplates.ItemIndex < 0) or (lbTemplates.ItemIndex >= lbTemplates.Items.Count) then Exit;
  ApplyTemplate(TVQBTemplateDef(lbTemplates.Items.Objects[lbTemplates.ItemIndex]));
end;


procedure TfrmVisualQueryBuilder.lbTemplatesDblClick(Sender: TObject);
begin
  HandleTemplateDrop;
end;


procedure TfrmVisualQueryBuilder.btnSendToEditorClick(Sender: TObject);
var
  SQL: String;
  Tab: TQueryTab;
begin
  SQL := Trim(SynMemoSQL.Text);
  if SQL = '' then Exit;
  Tab := MainForm.GetOrCreateEmptyQueryTab(True);
  if Tab = nil then Exit;
  Tab.Memo.Text := SQL;
  ModalResult := mrOk;
end;


function TfrmVisualQueryBuilder.SelectedTable: TDBObject;
begin
  Result := nil;
  if (lbTables.ItemIndex >= 0) and (lbTables.ItemIndex < lbTables.Items.Count) then
    Result := TDBObject(lbTables.Items.Objects[lbTables.ItemIndex]);
end;


function TfrmVisualQueryBuilder.SelectedColumnName: String;
begin
  Result := '';
  if (lbColumns.ItemIndex >= 0) and (lbColumns.ItemIndex < lbColumns.Items.Count) then
    Result := lbColumns.Items[lbColumns.ItemIndex];
end;


function TfrmVisualQueryBuilder.GetColumns(Obj: TDBObject): TStringList;
var
  Key: String;
  Cols: TTableColumnList;
  Col: TTableColumn;
begin
  Result := nil;
  if Obj = nil then Exit;
  Key := Obj.QuotedDbAndTableName;
  if FColumnsCache.TryGetValue(Key, Result) then Exit;
  Result := TStringList.Create;
  try
    Cols := Obj.TableColumns;
    try
      for Col in Cols do
        Result.Add(Col.Name);
    finally
      Cols.Free;
    end;
  except
    on E: Exception do
      ; // Read-only objects may not expose their columns, ignore that here
  end;
  FColumnsCache.AddOrSetValue(Key, Result);
end;


function TfrmVisualQueryBuilder.FirstColumnOf(Obj: TDBObject): String;
var
  Cols: TStringList;
begin
  Result := '';
  Cols := GetColumns(Obj);
  if (Cols <> nil) and (Cols.Count > 0) then
    Result := Cols[0];
end;


procedure TfrmVisualQueryBuilder.AddBaseTable(Obj: TDBObject);
var
  T: TVQBTable;
begin
  if Obj = nil then Exit;
  for T in FTables do
    if T.Obj = Obj then Exit;
  T := TVQBTable.Create;
  T.Obj := Obj;
  FTables.Add(T);
end;


function TfrmVisualQueryBuilder.FindTableInQuery(const TableName: String): TDBObject;
var
  T: TVQBTable;
  J: TVQBJoin;
begin
  Result := nil;
  if TableName = '' then Exit;
  for T in FTables do
    if SameText(T.Obj.Name, TableName) then Exit(T.Obj);
  for J in FJoins do
    if SameText(J.Obj.Name, TableName) then Exit(J.Obj);
end;


function TfrmVisualQueryBuilder.TableIsInQuery(Obj: TDBObject): Boolean;
var
  T: TVQBTable;
  J: TVQBJoin;
begin
  Result := False;
  if Obj = nil then Exit;
  for T in FTables do
    if T.Obj = Obj then Exit(True);
  for J in FJoins do
    if J.Obj = Obj then Exit(True);
end;


function TfrmVisualQueryBuilder.ExistingQueryTables: TArray<TDBObject>;
var
  T: TVQBTable;
  J: TVQBJoin;
  n: Integer;
begin
  SetLength(Result, FTables.Count + FJoins.Count);
  n := 0;
  for T in FTables do begin
    Result[n] := T.Obj;
    Inc(n);
  end;
  for J in FJoins do begin
    Result[n] := J.Obj;
    Inc(n);
  end;
end;


procedure TfrmVisualQueryBuilder.EnsureTableInQuery(Obj: TDBObject);
begin
  if TableIsInQuery(Obj) then Exit;
  if (FTables.Count = 0) and (FJoins.Count = 0) then
    AddBaseTable(Obj)
  else
    AddJoinFor(Obj);
end;


procedure TfrmVisualQueryBuilder.AddField(Obj: TDBObject; const Col: String);
var
  F: TVQBField;
begin
  if (Obj = nil) or (Col = '') then Exit;
  for F in FFields do
    if (F.Obj = Obj) and SameText(F.ColumnName, Col) then Exit;
  F := TVQBField.Create;
  F.Obj := Obj;
  F.ColumnName := Col;
  FFields.Add(F);
end;


procedure TfrmVisualQueryBuilder.AddAllFields(Obj: TDBObject);
var
  Cols: TStringList;
  i: Integer;
begin
  Cols := GetColumns(Obj);
  if Cols = nil then Exit;
  for i := 0 to Cols.Count - 1 do
    AddField(Obj, Cols[i]);
end;


procedure TfrmVisualQueryBuilder.AddJoinFor(Obj: TDBObject);
var
  J: TVQBJoin;
  Base, Candidate: TDBObject;
  FKs: TForeignKeyList;
  FK: TForeignKey;
  First: TDBObject;
begin
  if Obj = nil then Exit;
  // Joining the same table twice would need table aliases, which this builder
  // does not support yet, so simply ignore the second attempt.
  if TableIsInQuery(Obj) then Exit;

  J := TVQBJoin.Create;
  J.Obj := Obj;
  J.JoinType := 'INNER';
  J.LeftObj := nil;
  J.LeftColumn := '';
  J.RightColumn := '';

  First := nil;
  for Base in ExistingQueryTables do begin
    if First = nil then
      First := Base;
  end;

  // 1) Foreign keys defined on the new table, pointing to a table already in the query
  FKs := nil;
  try
    FKs := Obj.TableForeignKeys;
  except
    on E: Exception do FKs := nil;
  end;
  if FKs <> nil then try
    for FK in FKs do begin
      if (FK.Columns.Count = 0) or (FK.ForeignColumns.Count = 0) then Continue;
      Base := FindTableInQuery(FK.ReferenceTable);
      if Base <> nil then begin
        J.LeftObj := Base;
        J.LeftColumn := FK.ForeignColumns[0];
        J.RightColumn := FK.Columns[0];
        J.JoinType := 'LEFT';
        Break;
      end;
    end;
  finally
    FKs.Free;
  end;

  // 2) Foreign keys on already selected tables, pointing to the new table
  if J.LeftObj = nil then
    for Candidate in ExistingQueryTables do begin
      FKs := nil;
      try
        FKs := Candidate.TableForeignKeys;
      except
        on E: Exception do FKs := nil;
      end;
      if FKs <> nil then try
        for FK in FKs do begin
          if (FK.Columns.Count = 0) or (FK.ForeignColumns.Count = 0) then Continue;
          if SameText(FK.ReferenceTable, Obj.Name) then begin
            J.LeftObj := Candidate;
            J.LeftColumn := FK.Columns[0];
            J.RightColumn := FK.ForeignColumns[0];
            J.JoinType := 'LEFT';
            Break;
          end;
        end;
      finally
        FKs.Free;
      end;
      if J.LeftObj <> nil then Break;
    end;

  // 3) Fallback: connect to the first table with its first column, the user may adjust that
  if J.LeftObj = nil then begin
    J.LeftObj := First;
    if J.LeftObj <> nil then
      J.LeftColumn := FirstColumnOf(J.LeftObj);
    J.RightColumn := FirstColumnOf(Obj);
  end;

  FJoins.Add(J);
end;


procedure TfrmVisualQueryBuilder.AddConditionFor(Obj: TDBObject; const Col: String);
var
  C: TVQBCondition;
begin
  if (Obj = nil) or (Col = '') then Exit;
  C := TVQBCondition.Create;
  C.Obj := Obj;
  C.ColumnName := Col;
  C.Operator := '=';
  C.Value := '';
  if FConditions.Count > 0 then
    C.Conjunction := 'AND'
  else
    C.Conjunction := 'AND';
  FConditions.Add(C);
end;


procedure TfrmVisualQueryBuilder.AddGroupFor(Obj: TDBObject; const Col: String);
var
  S: TVQBSort;
begin
  if (Obj = nil) or (Col = '') then Exit;
  S := TVQBSort.Create;
  S.Obj := Obj;
  S.ColumnName := Col;
  FGroups.Add(S);
end;


procedure TfrmVisualQueryBuilder.AddSortFor(Obj: TDBObject; const Col: String);
var
  S: TVQBSort;
begin
  if (Obj = nil) or (Col = '') then Exit;
  S := TVQBSort.Create;
  S.Obj := Obj;
  S.ColumnName := Col;
  S.Direction := 'ASC';
  FSorts.Add(S);
end;


procedure TfrmVisualQueryBuilder.RemoveObjectRefs(Obj: TDBObject);
var
  i: Integer;
begin
  // Remove every block entry which points to the given table, so the generated
  // statement never references a table that is no longer part of the FROM/JOIN list.
  if Obj = nil then Exit;
  for i := FFields.Count - 1 downto 0 do
    if FFields[i].Obj = Obj then
      FFields.Delete(i);
  for i := FConditions.Count - 1 downto 0 do
    if FConditions[i].Obj = Obj then
      FConditions.Delete(i);
  for i := FGroups.Count - 1 downto 0 do
    if FGroups[i].Obj = Obj then
      FGroups.Delete(i);
  for i := FSorts.Count - 1 downto 0 do
    if FSorts[i].Obj = Obj then
      FSorts.Delete(i);
  for i := FJoins.Count - 1 downto 0 do
    if (FJoins[i].Obj = Obj) or (FJoins[i].LeftObj = Obj) then
      FJoins.Delete(i);
end;


procedure TfrmVisualQueryBuilder.ClearModel;
begin
  FTables.Clear;
  FFields.Clear;
  FJoins.Clear;
  FConditions.Clear;
  FGroups.Clear;
  FSorts.Clear;
  FLimit := 0;
end;

{ ------------------------------------------------------------------ }
{ Drag & drop                                                       }
{ ------------------------------------------------------------------ }

procedure TfrmVisualQueryBuilder.AttachDrag(AControl: TControl);
var
  i: Integer;
begin
  AControl.OnDragOver := CanvasDragOver;
  AControl.OnDragDrop := CanvasDragDrop;
  if AControl is TWinControl then
    for i := 0 to TWinControl(AControl).ControlCount - 1 do
      AttachDrag(TWinControl(AControl).Controls[i]);
end;


procedure TfrmVisualQueryBuilder.CanvasDragOver(Sender: TObject; Source: TObject;
  X, Y: Integer; State: TDragState; var Accept: Boolean);
begin
  Accept := (Source = lbTables) or (Source = lbColumns) or (Source = lbTemplates);
end;


function TfrmVisualQueryBuilder.KindOfSender(Sender: TObject): Integer;
var
  C: TControl;
begin
  Result := -1;
  if not (Sender is TControl) then Exit;
  C := TControl(Sender);
  while (C <> nil) and (C.Parent <> pnlBlocks) do
    C := C.Parent;
  if (C <> nil) and (C.Parent = pnlBlocks) then
    Result := C.Tag;
end;


procedure TfrmVisualQueryBuilder.CanvasDragDrop(Sender: TObject; Source: TObject;
  X, Y: Integer);
var
  Kind: Integer;
begin
  Kind := KindOfSender(Sender);
  if Source = lbTables then
    HandleTableDrop(Kind)
  else if Source = lbColumns then
    HandleColumnDrop(Kind)
  else if Source = lbTemplates then
    HandleTemplateDrop;
end;


procedure TfrmVisualQueryBuilder.HandleTableDrop(Kind: Integer);
var
  Obj: TDBObject;
begin
  Obj := SelectedTable;
  if Obj = nil then Exit;
  case Kind of
    Ord(vbkJoin):
      AddJoinFor(Obj);
    Ord(vbkSelect): begin
      EnsureTableInQuery(Obj);
      AddAllFields(Obj);
    end;
    Ord(vbkWhere): begin
      EnsureTableInQuery(Obj);
      AddConditionFor(Obj, FirstColumnOf(Obj));
    end;
    Ord(vbkGroupBy): begin
      EnsureTableInQuery(Obj);
      AddGroupFor(Obj, FirstColumnOf(Obj));
    end;
    Ord(vbkOrderBy): begin
      EnsureTableInQuery(Obj);
      AddSortFor(Obj, FirstColumnOf(Obj));
    end;
    Ord(vbkFrom):
      AddBaseTable(Obj);
  else
    // Dropped on the free canvas area: the active category decides what to do
    if FCurrentCategory = vqcJoin then
      AddJoinFor(Obj)
    else if (FTables.Count = 0) and (FJoins.Count = 0) then
      AddBaseTable(Obj)
    else
      AddJoinFor(Obj);
  end;
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.HandleColumnDrop(Kind: Integer);
var
  Obj: TDBObject;
  Col: String;
begin
  Obj := FSelectedColumnTable;
  Col := SelectedColumnName;
  if Obj = nil then
    Obj := SelectedTable;
  if (Obj = nil) or (Col = '') then Exit;
  EnsureTableInQuery(Obj);
  case Kind of
    Ord(vbkWhere):
      AddConditionFor(Obj, Col);
    Ord(vbkGroupBy):
      AddGroupFor(Obj, Col);
    Ord(vbkOrderBy):
      AddSortFor(Obj, Col);
  else
    AddField(Obj, Col);
  end;
  RequestRender;
end;


{ ------------------------------------------------------------------ }
{ Left panel events                                                 }
{ ------------------------------------------------------------------ }

procedure TfrmVisualQueryBuilder.ListBoxMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if Button = mbLeft then
    TListBox(Sender).BeginDrag(False, 8);
end;


procedure TfrmVisualQueryBuilder.lbTablesClick(Sender: TObject);
begin
  RefreshColumns;
end;


procedure TfrmVisualQueryBuilder.lbTablesDblClick(Sender: TObject);
var
  Obj: TDBObject;
begin
  Obj := SelectedTable;
  if Obj = nil then Exit;
  EnsureTableInQuery(Obj);
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.lbColumnsDblClick(Sender: TObject);
var
  Obj: TDBObject;
  Col: String;
begin
  Obj := FSelectedColumnTable;
  Col := SelectedColumnName;
  if (Obj = nil) or (Col = '') then Exit;
  EnsureTableInQuery(Obj);
  AddField(Obj, Col);
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.comboDatabaseChange(Sender: TObject);
begin
  if FUpdating then Exit;
  ClearModel;
  lbColumns.Items.Clear;
  FSelectedColumnTable := nil;
  RefreshTables;
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.editSearchChange(Sender: TObject);
begin
  if FUpdating then Exit;
  RefreshTables;
end;


{ ------------------------------------------------------------------ }
{ Block rendering                                                   }
{ ------------------------------------------------------------------ }

procedure TfrmVisualQueryBuilder.WMVQBRender(var Msg: TMessage);
begin
  RenderBlocks;
end;


procedure TfrmVisualQueryBuilder.RequestRender;
begin
  PostMessage(Handle, WM_VQB_RENDER, 0, 0);
end;


procedure TfrmVisualQueryBuilder.RenderBlocks;
begin
  if FConnection = nil then Exit;
  FUpdating := True;
  try
    FCards.Clear;
    while pnlBlocks.ControlCount > 0 do
      pnlBlocks.Controls[pnlBlocks.ControlCount - 1].Free;
    FChoices.Clear;

    BuildSelectCard;
    BuildFromCard;
    BuildJoinCard;
    BuildWhereCard;
    BuildGroupCard;
    BuildOrderCard;
    BuildLimitCard;

    LayoutCards;
    FLastBlockWidth := pnlBlocks.ClientWidth;
  finally
    FUpdating := False;
  end;
  UpdateSQLPreview;
end;


procedure TfrmVisualQueryBuilder.pnlBlocksResize(Sender: TObject);
begin
  if FUpdating then Exit;
  // This may fire while the DFM is being streamed, before the lists exist
  if (FConnection = nil) or (pnlBlocks = nil) or (FCards = nil) then Exit;
  if Abs(pnlBlocks.ClientWidth - FLastBlockWidth) <= 20 then Exit;
  RenderBlocks;
end;


procedure TfrmVisualQueryBuilder.LayoutCards;
var
  i, y: Integer;
  Card: TPanel;
begin
  // The block container is not aligned, so growing its height actually makes the
  // scroll box show vertical scroll bars.
  pnlBlocks.Left := 0;
  pnlBlocks.Top := 0;
  pnlBlocks.Width := sbCanvas.ClientWidth;
  y := 10;
  for i := 0 to FCards.Count - 1 do begin
    Card := FCards[i];
    Card.Left := 12;
    Card.Width := Max(320, pnlBlocks.Width - 46);
    Card.Top := y;
    Inc(y, Card.Height + 10);
  end;
  pnlBlocks.Height := y + 10;
end;


function TfrmVisualQueryBuilder.CreateCard(Kind: TVQBBlockKind; const ATitle: String): TPanel;
begin
  // Rounded Scratch-like card, which paints its own coloured header
  Result := TVQBCard.Create(pnlBlocks, ATitle, BlockColor(Kind));
  Result.Parent := pnlBlocks;
  Result.Tag := Ord(Kind);
  Result.Font.Assign(Font);
  Result.Width := Max(320, pnlBlocks.ClientWidth - 46);
  Result.Height := 60;
  FCards.Add(Result);
end;


function TfrmVisualQueryBuilder.MakeLabel(AParent: TWinControl; ALeft, ATop,
  AWidth: Integer; const ACaption: String; AColor: TColor): TLabel;
begin
  Result := TLabel.Create(AParent);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.SetBounds(ALeft, ATop, Max(20, AWidth), 20);
  Result.Caption := ACaption;
  Result.Font.Color := AColor;
  Result.Transparent := True;
  Result.EllipsisPosition := epEndEllipsis;
  Result.Layout := tlCenter;
end;


function TfrmVisualQueryBuilder.MakeCombo(AParent: TWinControl; ALeft, ATop,
  AWidth: Integer; const AItems: array of String): TComboBox;
var
  i: Integer;
begin
  Result := TComboBox.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, AWidth, 25);
  Result.Style := csDropDownList;
  for i := Low(AItems) to High(AItems) do
    Result.Items.Add(AItems[i]);
  if Result.Items.Count > 0 then
    Result.ItemIndex := 0;
end;


function TfrmVisualQueryBuilder.MakeEdit(AParent: TWinControl; ALeft, ATop,
  AWidth: Integer): TEdit;
begin
  Result := TEdit.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, AWidth, 25);
end;


function TfrmVisualQueryBuilder.MakeButton(AParent: TWinControl; ALeft, ATop,
  AWidth: Integer; const ACaption: String): TButton;
begin
  Result := TButton.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, AWidth, 26);
  Result.Caption := ACaption;
end;


procedure TfrmVisualQueryBuilder.AddColumnsToCombo(CB: TComboBox; Obj: TDBObject);
var
  Cols: TStringList;
  i: Integer;
  Choice: TVQBColumnChoice;
begin
  Cols := GetColumns(Obj);
  if Cols = nil then Exit;
  for i := 0 to Cols.Count - 1 do begin
    Choice := TVQBColumnChoice.Create;
    Choice.Obj := Obj;
    Choice.ColumnName := Cols[i];
    FChoices.Add(Choice);
    CB.Items.AddObject(Obj.Name + '.' + Cols[i], Choice);
  end;
end;


procedure TfrmVisualQueryBuilder.FillColumnCombo(CB: TComboBox; SelectedObj: TDBObject;
  const SelectedColumn: String);
var
  T: TVQBTable;
  J: TVQBJoin;
  i: Integer;
  Choice: TVQBColumnChoice;
begin
  CB.Items.BeginUpdate;
  try
    CB.Items.Clear;
    for T in FTables do
      AddColumnsToCombo(CB, T.Obj);
    for J in FJoins do
      AddColumnsToCombo(CB, J.Obj);
  finally
    CB.Items.EndUpdate;
  end;
  CB.ItemIndex := -1;
  if SelectedObj = nil then Exit;
  for i := 0 to CB.Items.Count - 1 do begin
    Choice := TVQBColumnChoice(CB.Items.Objects[i]);
    if (Choice <> nil) and (Choice.Obj = SelectedObj) and SameText(Choice.ColumnName, SelectedColumn) then begin
      CB.ItemIndex := i;
      Break;
    end;
  end;
  if (CB.ItemIndex < 0) and (CB.Items.Count > 0) then
    CB.ItemIndex := 0;
end;


procedure TfrmVisualQueryBuilder.BuildSelectCard;
var
  Card: TPanel;
  i, y, R, W: Integer;
  F: TVQBField;
  lbl: TLabel;
  cb: TComboBox;
  ed: TEdit;
  btn: TButton;
begin
  Card := CreateCard(vbkSelect, _('SELECT - columns'));
  R := Card.Width - 8;
  y := 34;

  if FFields.Count = 0 then begin
    MakeLabel(Card, 10, y, R - 20, _('No columns yet - drag a column from the left into this block.'), clGray);
    Inc(y, 26);
  end;

  for i := 0 to FFields.Count - 1 do begin
    F := FFields[i];
    cb := MakeCombo(Card, 8, y, 96, ['', 'COUNT', 'SUM', 'AVG', 'MIN', 'MAX']);
    if F.Aggregate = '' then
      cb.ItemIndex := 0
    else
      cb.ItemIndex := cb.Items.IndexOf(F.Aggregate);
    cb.Tag := i * 4 + 0;
    cb.OnChange := FieldComboChange;

    W := Max(60, (R - 170) - 112);
    lbl := MakeLabel(Card, 112, y + 2, W, QualifiedColumn(F.Obj, F.ColumnName), clWindowText);
    lbl.Font.Style := [fsBold];

    ed := MakeEdit(Card, R - 170, y, 128);
    ed.Text := F.Alias;
    ed.TextHint := _('alias');
    ed.Tag := i * 4 + 1;
    ed.OnChange := FieldEditChange;

    btn := MakeButton(Card, R - 34, y, 30, 'x');
    btn.Tag := i;
    btn.OnClick := btnRemoveFieldClick;

    Inc(y, 30);
  end;

  btn := MakeButton(Card, 8, y + 6, 170, _('+ Add all columns'));
  btn.Tag := Ord(vbkSelect);
  btn.OnClick := btnCardAddClick;

  Card.Height := y + 44;
  AttachDrag(Card);
end;


procedure TfrmVisualQueryBuilder.BuildFromCard;
var
  Card: TPanel;
  i, y, R: Integer;
  lbl: TLabel;
  btn: TButton;
  T: TVQBTable;
begin
  Card := CreateCard(vbkFrom, _('FROM - tables'));
  R := Card.Width - 8;
  y := 34;

  if FTables.Count = 0 then begin
    MakeLabel(Card, 10, y, R - 20, _('Drop the first table here to start the query.'), clGray);
    Inc(y, 26);
  end;

  for i := 0 to FTables.Count - 1 do begin
    T := FTables[i];
    lbl := MakeLabel(Card, 10, y + 2, R - 50, T.Obj.QuotedDbAndTableName, clWindowText);
    lbl.Font.Style := [fsBold];
    btn := MakeButton(Card, R - 34, y, 30, 'x');
    btn.Tag := i;
    btn.OnClick := btnRemoveTableClick;
    Inc(y, 30);
  end;

  btn := MakeButton(Card, 8, y + 6, 170, _('+ Add selected table'));
  btn.Tag := Ord(vbkFrom);
  btn.OnClick := btnCardAddClick;

  Card.Height := y + 44;
  AttachDrag(Card);
end;


procedure TfrmVisualQueryBuilder.BuildJoinCard;
var
  Card: TPanel;
  i, y, R, W: Integer;
  J: TVQBJoin;
  cb: TComboBox;
  lbl: TLabel;
  btn: TButton;
begin
  Card := CreateCard(vbkJoin, _('JOIN - related tables'));
  R := Card.Width - 8;
  y := 34;

  if FJoins.Count = 0 then begin
    MakeLabel(Card, 10, y, R - 20, _('Drop a second table here to combine it with the first one.'), clGray);
    Inc(y, 26);
  end;

  for i := 0 to FJoins.Count - 1 do begin
    J := FJoins[i];

    // First line: join type + table name + remove button
    cb := MakeCombo(Card, 8, y, 96, ['INNER', 'LEFT', 'RIGHT', 'FULL']);
    cb.ItemIndex := Max(0, cb.Items.IndexOf(J.JoinType));
    cb.Tag := i * 4 + 0;
    cb.OnChange := JoinComboChange;
    lbl := MakeLabel(Card, 112, y + 2, R - 160, J.Obj.QuotedDbAndTableName, clWindowText);
    lbl.Font.Style := [fsBold];
    btn := MakeButton(Card, R - 34, y, 30, 'x');
    btn.Tag := i;
    btn.OnClick := btnRemoveJoinClick;
    Inc(y, 30);

    // Second line: ON left.column = right.column
    W := (R - 8 - 30 - 16) div 2;
    cb := MakeCombo(Card, 8, y, W, []);
    FillColumnCombo(cb, J.LeftObj, J.LeftColumn);
    cb.Tag := i * 4 + 1;
    cb.OnChange := JoinComboChange;
    lbl := MakeLabel(Card, 8 + W + 4, y + 2, 24, '=', clWindowText);
    lbl.Font.Style := [fsBold];
    lbl.Alignment := taCenter;
    cb := MakeCombo(Card, 8 + W + 30, y, W, []);
    FillColumnCombo(cb, J.Obj, J.RightColumn);
    cb.Tag := i * 4 + 2;
    cb.OnChange := JoinComboChange;
    Inc(y, 30);
  end;

  btn := MakeButton(Card, 8, y + 6, 170, _('+ Add selected table'));
  btn.Tag := Ord(vbkJoin);
  btn.OnClick := btnCardAddClick;

  Card.Height := y + 44;
  AttachDrag(Card);
end;


procedure TfrmVisualQueryBuilder.BuildWhereCard;
var
  Card: TPanel;
  i, y, R, W: Integer;
  C: TVQBCondition;
  cb: TComboBox;
  ed: TEdit;
  btn: TButton;
begin
  Card := CreateCard(vbkWhere, _('WHERE - conditions'));
  R := Card.Width - 8;
  y := 34;

  if FConditions.Count = 0 then begin
    MakeLabel(Card, 10, y, R - 20, _('Drop a column here to filter the result.'), clGray);
    Inc(y, 26);
  end;

  for i := 0 to FConditions.Count - 1 do begin
    C := FConditions[i];
    cb := MakeCombo(Card, 8, y, 76, ['AND', 'OR']);
    cb.ItemIndex := Max(0, cb.Items.IndexOf(C.Conjunction));
    cb.Tag := i * 4 + 3;
    cb.OnChange := ConditionComboChange;

    W := (R - 8) - 8 - 76 - 6 - 96 - 6 - 150 - 6 - 34;
    W := Max(90, W);
    cb := MakeCombo(Card, 90, y, W, []);
    FillColumnCombo(cb, C.Obj, C.ColumnName);
    cb.Tag := i * 4 + 0;
    cb.OnChange := ConditionComboChange;

    cb := MakeCombo(Card, 90 + W + 6, y, 96, ['=', '<>', '>', '>=', '<', '<=',
      'LIKE', 'NOT LIKE', 'IN', 'BETWEEN', 'IS NULL', 'IS NOT NULL']);
    cb.ItemIndex := Max(0, cb.Items.IndexOf(C.Operator));
    cb.Tag := i * 4 + 1;
    cb.OnChange := ConditionComboChange;

    ed := MakeEdit(Card, 90 + W + 6 + 96 + 6, y, Max(80, R - (90 + W + 6 + 96 + 6) - 40));
    ed.Text := C.Value;
    ed.TextHint := _('value');
    ed.Tag := i * 4 + 2;
    ed.OnChange := ConditionEditChange;

    btn := MakeButton(Card, R - 34, y, 30, 'x');
    btn.Tag := i;
    btn.OnClick := btnRemoveConditionClick;

    Inc(y, 30);
  end;

  btn := MakeButton(Card, 8, y + 6, 170, _('+ Add condition'));
  btn.Tag := Ord(vbkWhere);
  btn.OnClick := btnCardAddClick;

  Card.Height := y + 44;
  AttachDrag(Card);
end;


procedure TfrmVisualQueryBuilder.BuildGroupCard;
var
  Card: TPanel;
  i, y, R: Integer;
  S: TVQBSort;
  cb: TComboBox;
  btn: TButton;
begin
  Card := CreateCard(vbkGroupBy, _('GROUP BY - grouping'));
  R := Card.Width - 8;
  y := 34;

  if FGroups.Count = 0 then begin
    MakeLabel(Card, 10, y, R - 20, _('Optional - drop a column here to group the result.'), clGray);
    Inc(y, 26);
  end;

  for i := 0 to FGroups.Count - 1 do begin
    S := FGroups[i];
    cb := MakeCombo(Card, 8, y, R - 50, []);
    FillColumnCombo(cb, S.Obj, S.ColumnName);
    cb.Tag := 1000 + i * 4 + 0;
    cb.OnChange := SortComboChange;

    btn := MakeButton(Card, R - 34, y, 30, 'x');
    btn.Tag := i;
    btn.OnClick := btnRemoveGroupClick;
    Inc(y, 30);
  end;

  btn := MakeButton(Card, 8, y + 6, 170, _('+ Add grouping'));
  btn.Tag := Ord(vbkGroupBy);
  btn.OnClick := btnCardAddClick;

  Card.Height := y + 44;
  AttachDrag(Card);
end;


procedure TfrmVisualQueryBuilder.BuildOrderCard;
var
  Card: TPanel;
  i, y, R: Integer;
  S: TVQBSort;
  cb: TComboBox;
  btn, btn2: TButton;
begin
  Card := CreateCard(vbkOrderBy, _('ORDER BY - sorting'));
  R := Card.Width - 8;
  y := 34;

  if FSorts.Count = 0 then begin
    MakeLabel(Card, 10, y, R - 20, _('Optional - drop a column here to sort the result.'), clGray);
    Inc(y, 26);
  end;

  for i := 0 to FSorts.Count - 1 do begin
    S := FSorts[i];
    cb := MakeCombo(Card, 8, y, Max(90, R - 188), []);
    FillColumnCombo(cb, S.Obj, S.ColumnName);
    cb.Tag := i * 4 + 0;
    cb.OnChange := SortComboChange;

    cb := MakeCombo(Card, R - 172, y, 78, ['ASC', 'DESC']);
    cb.ItemIndex := Max(0, cb.Items.IndexOf(S.Direction));
    cb.Tag := i * 4 + 1;
    cb.OnChange := SortComboChange;

    btn2 := MakeButton(Card, R - 90, y, 24, '^');
    btn2.Tag := i;
    btn2.OnClick := btnSortUpClick;

    btn2 := MakeButton(Card, R - 62, y, 24, 'v');
    btn2.Tag := i;
    btn2.OnClick := btnSortDownClick;

    btn := MakeButton(Card, R - 34, y, 30, 'x');
    btn.Tag := i;
    btn.OnClick := btnRemoveSortClick;
    Inc(y, 30);
  end;

  btn := MakeButton(Card, 8, y + 6, 170, _('+ Add sorting'));
  btn.Tag := Ord(vbkOrderBy);
  btn.OnClick := btnCardAddClick;

  Card.Height := y + 44;
  AttachDrag(Card);
end;


procedure TfrmVisualQueryBuilder.BuildLimitCard;
var
  Card: TPanel;
  ed: TEdit;
begin
  Card := CreateCard(vbkLimit, _('LIMIT - number of rows'));
  ed := MakeEdit(Card, 8, 36, 120);
  if FLimit > 0 then
    ed.Text := IntToStr(FLimit);
  ed.TextHint := _('e.g. 100');
  ed.OnChange := LimitEditChange;
  MakeLabel(Card, 136, 40, Card.Width - 160, _('Empty or 0 means "all rows".'), clGray);
  Card.Height := 34 + 34 + 14;
  AttachDrag(Card);
end;

{ ------------------------------------------------------------------ }
{ Row event handlers                                                }
{ ------------------------------------------------------------------ }

procedure TfrmVisualQueryBuilder.btnCardAddClick(Sender: TObject);
var
  Kind: TVQBBlockKind;
  Obj: TDBObject;
begin
  Kind := TVQBBlockKind(TControl(Sender).Tag);
  Obj := SelectedTable;
  case Kind of
    vbkSelect: begin
      if Obj <> nil then begin
        EnsureTableInQuery(Obj);
        AddAllFields(Obj);
      end else if (FTables.Count = 0) and (FJoins.Count = 0) then
        Exit;
    end;
    vbkFrom: begin
      if Obj <> nil then
        AddBaseTable(Obj);
    end;
    vbkJoin: begin
      if Obj <> nil then
        AddJoinFor(Obj);
    end;
    vbkWhere: begin
      if (Obj <> nil) and (FirstColumnOf(Obj) <> '') then begin
        EnsureTableInQuery(Obj);
        AddConditionFor(Obj, FirstColumnOf(Obj));
      end;
    end;
    vbkGroupBy: begin
      if (Obj <> nil) and (FirstColumnOf(Obj) <> '') then begin
        EnsureTableInQuery(Obj);
        AddGroupFor(Obj, FirstColumnOf(Obj));
      end;
    end;
    vbkOrderBy: begin
      if (Obj <> nil) and (FirstColumnOf(Obj) <> '') then begin
        EnsureTableInQuery(Obj);
        AddSortFor(Obj, FirstColumnOf(Obj));
      end;
    end;
  end;
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.btnRemoveFieldClick(Sender: TObject);
var
  i: Integer;
begin
  i := TControl(Sender).Tag;
  if (i >= 0) and (i < FFields.Count) then
    FFields.Delete(i);
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.btnRemoveTableClick(Sender: TObject);
var
  i: Integer;
  Obj: TDBObject;
begin
  i := TControl(Sender).Tag;
  if (i >= 0) and (i < FTables.Count) then begin
    Obj := FTables[i].Obj;
    FTables.Delete(i);
    RemoveObjectRefs(Obj);
  end;
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.btnRemoveJoinClick(Sender: TObject);
var
  i: Integer;
  Obj: TDBObject;
begin
  i := TControl(Sender).Tag;
  if (i >= 0) and (i < FJoins.Count) then begin
    Obj := FJoins[i].Obj;
    RemoveObjectRefs(Obj);
  end;
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.btnRemoveConditionClick(Sender: TObject);
var
  i: Integer;
begin
  i := TControl(Sender).Tag;
  if (i >= 0) and (i < FConditions.Count) then
    FConditions.Delete(i);
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.btnRemoveGroupClick(Sender: TObject);
var
  i: Integer;
begin
  i := TControl(Sender).Tag;
  if (i >= 0) and (i < FGroups.Count) then
    FGroups.Delete(i);
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.btnRemoveSortClick(Sender: TObject);
var
  i: Integer;
begin
  i := TControl(Sender).Tag;
  if (i >= 0) and (i < FSorts.Count) then
    FSorts.Delete(i);
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.btnSortUpClick(Sender: TObject);
var
  i: Integer;
begin
  i := TControl(Sender).Tag;
  if (i > 0) and (i < FSorts.Count) then
    FSorts.Exchange(i, i - 1);
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.btnSortDownClick(Sender: TObject);
var
  i: Integer;
begin
  i := TControl(Sender).Tag;
  if (i >= 0) and (i < FSorts.Count - 1) then
    FSorts.Exchange(i, i + 1);
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.FieldComboChange(Sender: TObject);
var
  cb: TComboBox;
  i: Integer;
begin
  if FUpdating then Exit;
  cb := Sender as TComboBox;
  i := cb.Tag div 4;
  if (i < 0) or (i >= FFields.Count) then Exit;
  if cb.ItemIndex >= 0 then
    FFields[i].Aggregate := cb.Items[cb.ItemIndex]
  else
    FFields[i].Aggregate := '';
  UpdateSQLPreview;
end;


procedure TfrmVisualQueryBuilder.FieldEditChange(Sender: TObject);
var
  i: Integer;
begin
  if FUpdating then Exit;
  i := TControl(Sender).Tag div 4;
  if (i < 0) or (i >= FFields.Count) then Exit;
  FFields[i].Alias := Trim(TEdit(Sender).Text);
  UpdateSQLPreview;
end;


procedure TfrmVisualQueryBuilder.ConditionComboChange(Sender: TObject);
var
  cb: TComboBox;
  i, Slot: Integer;
  C: TVQBCondition;
  Choice: TVQBColumnChoice;
begin
  if FUpdating then Exit;
  cb := Sender as TComboBox;
  i := cb.Tag div 4;
  Slot := cb.Tag mod 4;
  if (i < 0) or (i >= FConditions.Count) then Exit;
  C := FConditions[i];
  case Slot of
    0: begin
      if cb.ItemIndex < 0 then Exit;
      Choice := TVQBColumnChoice(cb.Items.Objects[cb.ItemIndex]);
      if Choice = nil then Exit;
      C.Obj := Choice.Obj;
      C.ColumnName := Choice.ColumnName;
    end;
    1: begin
      if cb.ItemIndex >= 0 then
        C.Operator := cb.Items[cb.ItemIndex];
    end;
    3: begin
      if cb.ItemIndex >= 0 then
        C.Conjunction := cb.Items[cb.ItemIndex];
    end;
  end;
  UpdateSQLPreview;
end;


procedure TfrmVisualQueryBuilder.ConditionEditChange(Sender: TObject);
var
  i: Integer;
begin
  if FUpdating then Exit;
  i := TControl(Sender).Tag div 4;
  if (i < 0) or (i >= FConditions.Count) then Exit;
  FConditions[i].Value := TEdit(Sender).Text;
  UpdateSQLPreview;
end;


procedure TfrmVisualQueryBuilder.SortComboChange(Sender: TObject);
var
  cb: TComboBox;
  i, Slot, Tag: Integer;
  S: TVQBSort;
  Choice: TVQBColumnChoice;
begin
  if FUpdating then Exit;
  cb := Sender as TComboBox;
  Tag := cb.Tag;

  // Tags >= 1000 belong to GROUP BY rows, all others to ORDER BY rows
  if Tag >= 1000 then begin
    i := (Tag - 1000) div 4;
    if (i < 0) or (i >= FGroups.Count) then Exit;
    if cb.ItemIndex < 0 then Exit;
    Choice := TVQBColumnChoice(cb.Items.Objects[cb.ItemIndex]);
    if Choice = nil then Exit;
    S := FGroups[i];
    S.Obj := Choice.Obj;
    S.ColumnName := Choice.ColumnName;
    UpdateSQLPreview;
    Exit;
  end;

  i := Tag div 4;
  Slot := Tag mod 4;
  if (i < 0) or (i >= FSorts.Count) then Exit;
  S := FSorts[i];
  if Slot = 1 then begin
    if cb.ItemIndex >= 0 then
      S.Direction := cb.Items[cb.ItemIndex];
  end else begin
    if cb.ItemIndex < 0 then Exit;
    Choice := TVQBColumnChoice(cb.Items.Objects[cb.ItemIndex]);
    if Choice = nil then Exit;
    S.Obj := Choice.Obj;
    S.ColumnName := Choice.ColumnName;
  end;
  UpdateSQLPreview;
end;


procedure TfrmVisualQueryBuilder.JoinComboChange(Sender: TObject);
var
  cb: TComboBox;
  i, Slot: Integer;
  J: TVQBJoin;
  Choice: TVQBColumnChoice;
begin
  if FUpdating then Exit;
  cb := Sender as TComboBox;
  i := cb.Tag div 4;
  Slot := cb.Tag mod 4;
  if (i < 0) or (i >= FJoins.Count) then Exit;
  J := FJoins[i];
  case Slot of
    0: begin
      if cb.ItemIndex >= 0 then
        J.JoinType := cb.Items[cb.ItemIndex];
    end;
    1, 2: begin
      if cb.ItemIndex < 0 then Exit;
      Choice := TVQBColumnChoice(cb.Items.Objects[cb.ItemIndex]);
      if Choice = nil then Exit;
      if Slot = 1 then begin
        J.LeftObj := Choice.Obj;
        J.LeftColumn := Choice.ColumnName;
      end else
        J.RightColumn := Choice.ColumnName;
    end;
  end;
  UpdateSQLPreview;
end;


procedure TfrmVisualQueryBuilder.LimitEditChange(Sender: TObject);
begin
  if FUpdating then Exit;
  FLimit := StrToInt64Def(Trim(TEdit(Sender).Text), 0);
  if FLimit < 0 then FLimit := 0;
  UpdateSQLPreview;
end;

{ ------------------------------------------------------------------ }
{ SQL generation                                                    }
{ ------------------------------------------------------------------ }

function TfrmVisualQueryBuilder.QualifiedColumn(Obj: TDBObject; const Col: String): String;
begin
  if Col = '' then begin
    Result := '?';
    Exit;
  end;
  if Col = '*' then begin
    Result := '*';
    Exit;
  end;
  if Obj = nil then begin
    Result := Col;
    Exit;
  end;
  if (FTables.Count + FJoins.Count) > 1 then
    Result := Obj.Connection.QuoteIdent(Obj.Name) + '.' + Obj.Connection.QuoteIdent(Col)
  else
    Result := Obj.Connection.QuoteIdent(Col);
end;


function TfrmVisualQueryBuilder.FormatValue(Conn: TDBConnection; const AValue,
  AOperator: String): String;
var
  V, Inner: String;
  Parts: TArray<String>;
  i, p: Integer;
begin
  V := Trim(AValue);
  if (AOperator = 'IS NULL') or (AOperator = 'IS NOT NULL') then begin
    Result := '';
    Exit;
  end;
  if V = '' then begin
    Result := 'NULL';
    Exit;
  end;

  // IN (1, 2, 3): format each list member on its own
  if SameText(AOperator, 'IN') then begin
    if V[1] = '(' then begin
      // A sub query or an already parenthesized list is used as-is
      Result := V;
      Exit;
    end;
    Parts := V.Split([',']);
    Inner := '';
    for i := 0 to Length(Parts) - 1 do begin
      if Inner <> '' then
        Inner := Inner + ', ';
      Inner := Inner + FormatValue(Conn, Parts[i], '=');
    end;
    Result := Inner;
    Exit;
  end;

  // BETWEEN 1 AND 10: format both limits
  if SameText(AOperator, 'BETWEEN') then begin
    p := Pos(' AND ', UpperCase(V));
    if p > 0 then begin
      Result := FormatValue(Conn, Copy(V, 1, p - 1), '=') + ' AND ' +
        FormatValue(Conn, Copy(V, p + 5, MaxInt), '=');
      Exit;
    end;
  end;

  if SameText(V, 'NULL') or SameText(V, 'TRUE') or SameText(V, 'FALSE') then begin
    Result := UpperCase(V);
    Exit;
  end;
  if IsNumericText(V) then begin
    Result := V;
    Exit;
  end;
  if LooksLikeSQLExpression(V) then begin
    Result := V;
    Exit;
  end;
  Result := Conn.EscapeString(V);
end;


function TfrmVisualQueryBuilder.BuildSQL: String;
var
  Lines: TStringList;
  Conn: TDBConnection;
  i: Integer;
  Item, Item2, SelectPart, CondText: String;
  F: TVQBField;
  T: TVQBTable;
  J: TVQBJoin;
  C: TVQBCondition;
  S: TVQBSort;
begin
  Result := '';
  Conn := FConnection;
  if Conn = nil then Exit;
  if FTables.Count = 0 then Exit;

  Lines := TStringList.Create;
  try
    // --- SELECT list
    SelectPart := '';
    if FFields.Count = 0 then
      SelectPart := '*'
    else begin
      for i := 0 to FFields.Count - 1 do begin
        F := FFields[i];
        Item := QualifiedColumn(F.Obj, F.ColumnName);
        if F.Aggregate <> '' then
          Item := F.Aggregate + '(' + Item + ')';
        if F.Alias <> '' then
          Item := Item + ' AS ' + Conn.QuoteIdent(F.Alias);
        if SelectPart <> '' then
          SelectPart := SelectPart + ', ';
        SelectPart := SelectPart + Item;
      end;
    end;

    if (FLimit > 0) and (Conn.Parameters.NetTypeGroup = ngMSSQL) then
      Lines.Add('SELECT TOP ' + IntToStr(FLimit))
    else
      Lines.Add('SELECT');
    Lines.Add('  ' + SelectPart);

    // --- FROM
    if FTables.Count > 0 then begin
      Item := '';
      for i := 0 to FTables.Count - 1 do begin
        T := FTables[i];
        if Item <> '' then
          Item := Item + ', ';
        Item := Item + T.Obj.QuotedDbAndTableName;
      end;
      Lines.Add('FROM ' + Item);
    end;

    // --- JOINs
    for J in FJoins do begin
      if (J.LeftColumn = '') or (J.RightColumn = '') then
        Lines.Add(J.JoinType + ' JOIN ' + J.Obj.QuotedDbAndTableName + ' ON /* pick columns */ 1 = 0')
      else begin
        if J.LeftObj <> nil then
          Item := QualifiedColumn(J.LeftObj, J.LeftColumn)
        else
          Item := Conn.QuoteIdent(J.LeftColumn);
        Item2 := QualifiedColumn(J.Obj, J.RightColumn);
        Lines.Add(J.JoinType + ' JOIN ' + J.Obj.QuotedDbAndTableName + ' ON ' + Item + ' = ' + Item2);
      end;
    end;

    // --- WHERE
    for i := 0 to FConditions.Count - 1 do begin
      C := FConditions[i];
      CondText := QualifiedColumn(C.Obj, C.ColumnName) + ' ' + C.Operator;
      if (C.Operator <> 'IS NULL') and (C.Operator <> 'IS NOT NULL') then begin
        Item := FormatValue(Conn, C.Value, C.Operator);
        if C.Operator = 'IN' then begin
          if (Item <> '') and (Item[1] <> '(') then
            Item := '(' + Item + ')';
        end else if C.Operator = 'BETWEEN' then begin
          // Nothing special, the user may enter "1 AND 10"
        end;
        if Item <> '' then
          CondText := CondText + ' ' + Item;
      end;
      if i = 0 then
        Lines.Add('WHERE ' + CondText)
      else
        Lines.Add('  ' + C.Conjunction + ' ' + CondText);
    end;

    // --- GROUP BY
    if FGroups.Count > 0 then begin
      Item := '';
      for S in FGroups do begin
        if Item <> '' then
          Item := Item + ', ';
        Item := Item + QualifiedColumn(S.Obj, S.ColumnName);
      end;
      Lines.Add('GROUP BY ' + Item);
    end;

    // --- ORDER BY
    if FSorts.Count > 0 then begin
      Item := '';
      for S in FSorts do begin
        if Item <> '' then
          Item := Item + ', ';
        Item := Item + QualifiedColumn(S.Obj, S.ColumnName) + ' ' + S.Direction;
      end;
      Lines.Add('ORDER BY ' + Item);
    end;

    // --- LIMIT
    if FLimit > 0 then
      case Conn.Parameters.NetTypeGroup of
        ngMySQL, ngPgSQL, ngSQLite:
          Lines.Add('LIMIT ' + IntToStr(FLimit));
        ngMSSQL:
          ; // handled above via SELECT TOP
        ngInterbase:
          ; // not supported by the engine
      end;

    Result := Trim(Lines.Text);
  finally
    Lines.Free;
  end;
end;


procedure TfrmVisualQueryBuilder.UpdateSQLPreview;
begin
  SynMemoSQL.Text := BuildSQL;
end;

{ ------------------------------------------------------------------ }
{ Toolbar actions                                                   }
{ ------------------------------------------------------------------ }

procedure TfrmVisualQueryBuilder.btnRunClick(Sender: TObject);
var
  SQL: String;
  Query: TDBQuery;
  i, Row, ColCount: Integer;
  Started: TDateTime;
  OldCursor: TCursor;
begin
  SQL := Trim(SynMemoSQL.Text);
  if SQL = '' then Exit;
  if FConnection = nil then Exit;
  if not FConnection.Active then begin
    ErrorDialog(_('The connection is not active anymore.'));
    Exit;
  end;

  OldCursor := Screen.Cursor;
  Screen.Cursor := crHourGlass;
  Started := Now;
  Query := nil;
  try
    try
      Query := FConnection.Parameters.CreateQuery(FConnection);
      Query.SQL := SQL;
      Query.Execute;
      if Query.HasResult then begin
        ColCount := Query.ColumnCount;
        gridResults.ColCount := Max(1, ColCount);
        gridResults.RowCount := 2;
        gridResults.FixedRows := 1;
        for i := 0 to ColCount - 1 do
          gridResults.Cells[i, 0] := Query.ColumnNames[i];
        Row := 1;
        Query.First;
        while not Query.Eof do begin
          if Row >= gridResults.RowCount then
            gridResults.RowCount := Row + 100;
          for i := 0 to ColCount - 1 do
            if Query.IsNull(i) then
              gridResults.Cells[i, Row] := ''
            else
              gridResults.Cells[i, Row] := Query.Col(i);
          Inc(Row);
          if Row > 5000 then Break;
          Query.Next;
        end;
        gridResults.RowCount := Max(Row + 1, 2);
        lblResultInfo.Caption := f_('%s row(s) read in %.3f seconds.',
          [FormatFloat('#,##0', Row - 1), (Now - Started) * SecsPerDay]);
      end else begin
        lblResultInfo.Caption := f_('Statement executed in %.3f seconds.',
          [(Now - Started) * SecsPerDay]);
      end;
      pcBottom.ActivePage := tabResults;
    except
      on E: Exception do begin
        lblResultInfo.Caption := E.Message;
        ErrorDialog(E.Message);
      end;
    end;
  finally
    Query.Free;
    Screen.Cursor := OldCursor;
  end;
end;


procedure TfrmVisualQueryBuilder.btnCopySQLClick(Sender: TObject);
begin
  Clipboard.AsText := SynMemoSQL.Text;
end;


procedure TfrmVisualQueryBuilder.btnClearClick(Sender: TObject);
begin
  ClearModel;
  RequestRender;
end;


procedure TfrmVisualQueryBuilder.gridResultsSelectCell(Sender: TObject; ACol,
  ARow: Integer; var CanSelect: Boolean);
begin
  CanSelect := True;
end;

end.
