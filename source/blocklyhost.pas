unit blocklyhost;

// Blockly query builder host.
//
// The drag & drop editor lives in res/web/blockly-query-builder (HTML, CSS,
// JavaScript, plus a vendored copy of Google's Blockly). This form brings it
// into HeidiSQL and connects it with the current session:
//
//   host -> page : the tables and columns of the selected database
//   page -> host : the generated SQL, either to insert it or to run it
//
// Two modes are supported:
//
// 1. Embedded mode (WebView2), compiled when VQB_WEBVIEW2 is defined. It needs
//      - the Microsoft Edge WebView2 runtime (ships with Windows 11 and with
//        most Windows 10 installations, a standalone installer exists), and
//      - WebView2Loader.dll next to heidisql.exe. Vcl.Edge links that DLL when
//        the process starts, so the DLL has to be deployed with the executable.
//
//    Nothing has to be edited here for a normal build: build.php checks for
//    <Studio>\Redist\win64\WebView2Loader.dll (installed by the "EdgeView2 SDK"
//    package from GetIt), passes -DVQB_WEBVIEW2 only when that file exists and
//    copies it into out\. Builds without the DLL get the browser mode below
//    instead of an executable which might not start.
//
//    For an IDE build: add VQB_WEBVIEW2 to the project's conditional defines
//    and copy the DLL next to the executable (project option "Build events").
//
// 2. Browser mode, the fallback. The page is opened in the default browser, the
//    SQL is copied there with the page's "Copy SQL" button and pasted here with
//    "Paste SQL from clipboard".
//
// Neither mode changes the connection layer or the query engine, the form only
// fills a query tab which is already there.

// Manual switch. Keep it disabled and let build.php decide, or remove the space
// between "{" and "$" to force the embedded mode in an IDE build.
{ $DEFINE VQB_WEBVIEW2 }

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Classes, System.UITypes,
  System.JSON, Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.Clipbrd,
  {$IFDEF VQB_WEBVIEW2} blocklyedge, {$ENDIF}
  extra_controls, dbconnection, gnugettext;

const
  // Upper limit of tables which get sent to the page. Large schemas would
  // otherwise produce a huge JSON and endless dropdowns in the browser.
  VQB_BLOCKLY_MAX_TABLES = 200;

type
  TfrmBlocklyQueryBuilder = class(TExtForm)
    pnlToolbar: TPanel;
    lblDatabase: TLabel;
    comboDatabase: TComboBox;
    btnRefresh: TButton;
    btnReloadPage: TButton;
    btnSendToEditor: TButton;
    btnRun: TButton;
    btnOpenInBrowser: TButton;
    btnPasteClipboard: TButton;
    pnlBrowser: TPanel;
    lblHint: TLabel;
    pnlStatus: TPanel;
    lblStatus: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure comboDatabaseChange(Sender: TObject);
    procedure btnRefreshClick(Sender: TObject);
    procedure btnReloadPageClick(Sender: TObject);
    procedure btnSendToEditorClick(Sender: TObject);
    procedure btnRunClick(Sender: TObject);
    procedure btnOpenInBrowserClick(Sender: TObject);
    procedure btnPasteClipboardClick(Sender: TObject);
  private
    FConnection: TDBConnection;
    FSchema: TJSONObject;
    FIndexFile: String;
    FUpdating: Boolean;
    FPendingRun: Boolean;
    FSchemaPushes: Integer;
    FSchemaTimer: TTimer;
    {$IFDEF VQB_WEBVIEW2}
    FEdge: TBlocklyEdgeHost;
    {$ENDIF}
    function LocatePage: Boolean;
    procedure PopulateDatabases;
    function CurrentDatabase: String;
    function DialectName: String;
    procedure BuildSchemaJSON;
    procedure PushSchema;
    procedure ScheduleSchemaPush;
    procedure TimerSchemaPushTimer(Sender: TObject);
    procedure UpdateStatus(const Text: String);
    procedure UpdateButtons;
    procedure OpenInDefaultBrowser;
    procedure SendSQLToEditor(const SQL: String; AndRun: Boolean);
    procedure RequestSQLFromPage(AndRun: Boolean);
    procedure EdgeMessage(Sender: TObject; const Json: String);
  public
    property Connection: TDBConnection read FConnection write FConnection;
  end;

// Escapes a text for use inside a JavaScript string literal
function JsStringLiteral(const Text: String): String;
// Escapes a text for use inside a JSON string
function JsonEscape(const Text: String): String;
// Converts a local file name into a file:// URL
function FileNameToUrl(const FileName: String): String;

implementation

{$R *.dfm}

uses
  main, apphelpers;


function JsStringLiteral(const Text: String): String;
var
  i: Integer;
  C: Char;
begin
  Result := '"';
  for i := 1 to Length(Text) do begin
    C := Text[i];
    case C of
      '\': Result := Result + '\\';
      '"': Result := Result + '\"';
      #8: Result := Result + '\b';
      #9: Result := Result + '\t';
      #10: Result := Result + '\n';
      #12: Result := Result + '\f';
      #13: Result := Result + '\r';
    else
      if Ord(C) < 32 then
        Result := Result + '\u' + IntToHex(Ord(C), 4)
      else
        Result := Result + C;
    end;
  end;
  Result := Result + '"';
end;


function JsonEscape(const Text: String): String;
var
  i: Integer;
  C: Char;
begin
  Result := '';
  for i := 1 to Length(Text) do begin
    C := Text[i];
    case C of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #8: Result := Result + '\b';
      #9: Result := Result + '\t';
      #10: Result := Result + '\n';
      #12: Result := Result + '\f';
      #13: Result := Result + '\r';
    else
      if Ord(C) < 32 then
        Result := Result + '\u' + IntToHex(Ord(C), 4)
      else
        Result := Result + C;
    end;
  end;
end;


function FileNameToUrl(const FileName: String): String;
var
  i: Integer;
  C: Char;
  Path: String;
begin
  Path := StringReplace(FileName, '\', '/', [rfReplaceAll]);
  Result := '';
  for i := 1 to Length(Path) do begin
    C := Path[i];
    case C of
      ' ': Result := Result + '%20';
      '%': Result := Result + '%25';
      '#': Result := Result + '%23';
      '?': Result := Result + '%3F';
    else
      Result := Result + C;
    end;
  end;
  Result := 'file:///' + Result;
end;


{ ------------------------------------------------------------------ }
{ Form lifecycle                                                     }
{ ------------------------------------------------------------------ }

procedure TfrmBlocklyQueryBuilder.FormCreate(Sender: TObject);
var
  ProfileDir: String;
begin
  HasSizeGrip := True;
  DoubleBuffered := True;
  pnlBrowser.DoubleBuffered := True;

  FConnection := MainForm.ActiveConnection;
  FSchema := nil;
  FIndexFile := '';
  FUpdating := False;
  FPendingRun := False;
  FSchemaPushes := 0;

  FSchemaTimer := TTimer.Create(Self);
  FSchemaTimer.Interval := 700;
  FSchemaTimer.Enabled := False;
  FSchemaTimer.OnTimer := TimerSchemaPushTimer;

  lblHint.Caption := '';
  lblHint.Visible := False;

  if not LocatePage then begin
    lblHint.Caption := _('The block query builder files were not found. Expected them in ' +
      'the "blockly" folder next to heidisql.exe or in res\web\blockly-query-builder ' +
      'of the source tree.');
    lblHint.Visible := True;
    UpdateStatus(_('Block query builder files missing'));
    Exit;
  end;

  {$IFDEF VQB_WEBVIEW2}
  if not TBlocklyEdgeHost.RuntimeAvailable then begin
    lblHint.Caption := _('The Microsoft Edge WebView2 runtime is not installed, so the ' +
      'builder cannot be shown inside this window. Install the runtime ("Evergreen ' +
      'bootstrapper" from Microsoft) or use "Open in browser" and the clipboard.');
    lblHint.Visible := True;
    UpdateStatus(_('WebView2 runtime missing'));
    UpdateButtons;
    Exit;
  end;
  ProfileDir := GetEnvironmentVariable('LOCALAPPDATA');
  if Trim(ProfileDir) = '' then
    ProfileDir := GetTempDir;
  ProfileDir := IncludeTrailingPathDelimiter(ProfileDir) + 'HeidiSQL' + PathDelim + 'WebView2';
  FEdge := TBlocklyEdgeHost.Create(Self);
  FEdge.OnMessage := EdgeMessage;
  if FEdge.CreateBrowser(pnlBrowser, ProfileDir) then begin
    FEdge.Navigate(FileNameToUrl(FIndexFile));
    UpdateStatus(_('Loading the block query builder ...'));
  end else begin
    FreeAndNil(FEdge);
    lblHint.Caption := _('The embedded browser could not be started. Check that the ' +
      'Microsoft Edge WebView2 runtime and WebView2Loader.dll are installed. ' +
      'Use "Open in browser" instead.');
    lblHint.Visible := True;
    UpdateStatus(_('Embedded browser not available'));
  end;
  {$ELSE}
  lblHint.Caption := _('This build opens the block query builder in your default browser. ' +
    'Build the SQL there, press "Copy SQL" and then "Paste SQL from clipboard" here. ' +
    'See blocklyhost.pas for the embedded WebView2 mode.');
  lblHint.Visible := True;
  UpdateStatus(_('Browser mode - click "Open in browser" to start'));
  {$ENDIF}

  UpdateButtons;
end;


procedure TfrmBlocklyQueryBuilder.FormDestroy(Sender: TObject);
begin
  FSchemaTimer.Enabled := False;
  FreeAndNil(FSchema);
end;


procedure TfrmBlocklyQueryBuilder.FormShow(Sender: TObject);
begin
  if FConnection = nil then begin
    lblStatus.Caption := _('No active connection. Please open a session first.');
    UpdateButtons;
    Exit;
  end;
  PopulateDatabases;
end;


function TfrmBlocklyQueryBuilder.LocatePage: Boolean;
var
  BaseDir: String;
begin
  Result := False;
  BaseDir := IncludeTrailingPathDelimiter(GetAppDir);
  FIndexFile := BaseDir + 'blockly' + PathDelim + 'index.html';
  if not FileExists(FIndexFile) then begin
    // Running from the source tree / out folder
    FIndexFile := BaseDir + '..' + PathDelim + 'res' + PathDelim + 'web' + PathDelim +
      'blockly-query-builder' + PathDelim + 'index.html';
    if not FileExists(FIndexFile) then begin
      FIndexFile := '';
      Exit;
    end;
  end;
  Result := True;
end;


procedure TfrmBlocklyQueryBuilder.UpdateStatus(const Text: String);
begin
  lblStatus.Caption := Text;
end;


procedure TfrmBlocklyQueryBuilder.UpdateButtons;
begin
  btnSendToEditor.Enabled := (FConnection <> nil) and (FIndexFile <> '');
  btnRun.Enabled := btnSendToEditor.Enabled;
  btnPasteClipboard.Enabled := FConnection <> nil;
  btnOpenInBrowser.Enabled := FIndexFile <> '';
  btnReloadPage.Enabled := FIndexFile <> '';
  btnRefresh.Enabled := (FConnection <> nil) and (FIndexFile <> '');
  comboDatabase.Enabled := FConnection <> nil;
end;


{ ------------------------------------------------------------------ }
{ Database selection and schema                                      }
{ ------------------------------------------------------------------ }

procedure TfrmBlocklyQueryBuilder.PopulateDatabases;
var
  Databases: TStringList;
  i, Wanted: Integer;
begin
  if FConnection = nil then Exit;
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
  ScheduleSchemaPush;
end;


function TfrmBlocklyQueryBuilder.CurrentDatabase: String;
begin
  Result := '';
  if FConnection = nil then Exit;
  if (comboDatabase.ItemIndex >= 0) and (Trim(comboDatabase.Text) <> '') then
    Result := Trim(comboDatabase.Text)
  else
    Result := FConnection.Database;
end;


function TfrmBlocklyQueryBuilder.DialectName: String;
begin
  Result := 'mysql';
  if FConnection = nil then Exit;
  case FConnection.Parameters.NetTypeGroup of
    ngMySQL: Result := 'mysql';
    ngMSSQL: Result := 'mssql';
    ngPgSQL: Result := 'postgres';
    ngSQLite: Result := 'sqlite';
    ngInterbase: Result := 'firebird';
  end;
end;


procedure TfrmBlocklyQueryBuilder.BuildSchemaJSON;
var
  Root, TableObj: TJSONObject;
  Tables, Columns: TJSONArray;
  Objects: TDBObjectList;
  Obj: TDBObject;
  Cols: TTableColumnList;
  Col: TTableColumn;
  DbName: String;
begin
  FreeAndNil(FSchema);
  DbName := CurrentDatabase;
  Root := TJSONObject.Create;
  Tables := TJSONArray.Create;
  Root.AddPair('database', TJSONString.Create(DbName));
  Root.AddPair('tables', Tables);
  FSchema := Root;
  if (FConnection = nil) or (DbName = '') then Exit;

  Objects := nil;
  try
    Objects := FConnection.GetDBObjects(DbName);
  except
    on E: Exception do begin
      UpdateStatus(f_('Could not read the tables of "%s": %s', [DbName, E.Message]));
      Exit;
    end;
  end;
  if Objects = nil then Exit;

  for Obj in Objects do begin
    if not (Obj.NodeType in [lntTable, lntView]) then Continue;
    if Tables.Count >= VQB_BLOCKLY_MAX_TABLES then Break;
    TableObj := TJSONObject.Create;
    TableObj.AddPair('name', TJSONString.Create(Obj.Name));
    Columns := TJSONArray.Create;
    TableObj.AddPair('columns', Columns);
    try
      Cols := Obj.TableColumns;
      try
        for Col in Cols do
          if Trim(Col.Name) <> '' then
            Columns.Add(Col.Name);
      finally
        Cols.Free;
      end;
    except
      on E: Exception do ;
      // Views and other read only objects may not expose their columns.
      // They are still usable, just without a preselected column list.
    end;
    Tables.AddElement(TableObj);
  end;
end;


procedure TfrmBlocklyQueryBuilder.PushSchema;
{$IFNDEF VQB_WEBVIEW2}
begin
  // Browser mode: there is no bridge, the page keeps its demo schema until the
  // user picks tables and columns manually.
end;
{$ELSE}
begin
  BuildSchemaJSON;
  if (FEdge = nil) or (FSchema = nil) then Exit;
  if FEdge.ExecuteScript('VQB.setDialect(' + JsStringLiteral(DialectName) + ');') then begin
    if FEdge.ExecuteScript('VQB.receiveSchema(' + JsStringLiteral(FSchema.ToString) + ');') then begin
      if FSchema.GetValue('tables') is TJSONArray then
        UpdateStatus(f_('Schema sent: %s, %d tables',
          [CurrentDatabase, TJSONArray(FSchema.GetValue('tables')).Count]));
      FSchemaTimer.Enabled := False;
    end;
  end;
end;
{$ENDIF}


procedure TfrmBlocklyQueryBuilder.ScheduleSchemaPush;
begin
  FSchemaPushes := 0;
  FSchemaTimer.Enabled := True;
end;


procedure TfrmBlocklyQueryBuilder.TimerSchemaPushTimer(Sender: TObject);
begin
  // The page needs a moment to load, so the push is retried a few times
  Inc(FSchemaPushes);
  PushSchema;
  if FSchemaPushes >= 5 then
    FSchemaTimer.Enabled := False;
end;


{ ------------------------------------------------------------------ }
{ Sending SQL to the query tab                                       }
{ ------------------------------------------------------------------ }

procedure TfrmBlocklyQueryBuilder.SendSQLToEditor(const SQL: String; AndRun: Boolean);
var
  Tab: TQueryTab;
begin
  if Trim(SQL) = '' then begin
    UpdateStatus(_('The page did not produce any SQL yet.'));
    Exit;
  end;
  Tab := MainForm.GetOrCreateEmptyQueryTab(True);
  if Tab = nil then Exit;
  Tab.Memo.Text := SQL;
  Tab.TabSheet.Show;
  if AndRun then
    MainForm.actExecuteQueryExecute(Self);
  // Close the builder last, so the modal loop ends after the query started
  ModalResult := mrOk;
end;


procedure TfrmBlocklyQueryBuilder.RequestSQLFromPage(AndRun: Boolean);
begin
  {$IFDEF VQB_WEBVIEW2}
  FPendingRun := AndRun;
  if (FEdge <> nil) and FEdge.ExecuteScript(
    'if (window.chrome && window.chrome.webview) { chrome.webview.postMessage(' +
    'JSON.stringify({type:"sql", sql: VQB.generate()})); }') then begin
    UpdateStatus(_('Reading the SQL from the page ...'));
    Exit;
  end;
  {$ENDIF}
  // No page bridge - fall back to the clipboard
  btnPasteClipboardClick(Self);
end;


procedure TfrmBlocklyQueryBuilder.EdgeMessage(Sender: TObject; const Json: String);
var
  Data: TJSONValue;
  MsgType, SQL: String;
  Obj: TJSONObject;
begin
  Data := TJSONObject.ParseJSONValue(Json);
  if Data = nil then Exit;
  try
    if not (Data is TJSONObject) then Exit;
    Obj := TJSONObject(Data);
    MsgType := '';
    SQL := '';
    if Obj.GetValue('type') <> nil then
      MsgType := Obj.GetValue('type').Value;
    if Obj.GetValue('sql') <> nil then
      SQL := Obj.GetValue('sql').Value;

    if MsgType = 'ready' then begin
      // The page finished loading - hand it the real schema
      ScheduleSchemaPush;
    end else if MsgType = 'run' then begin
      SendSQLToEditor(SQL, True);
    end else if MsgType = 'insert' then begin
      SendSQLToEditor(SQL, False);
    end else if MsgType = 'sql' then begin
      // Reply to the SQL request of the "Send to SQL editor" / "Run" buttons
      SendSQLToEditor(SQL, FPendingRun);
      FPendingRun := False;
    end;
  finally
    Data.Free;
  end;
end;


{ ------------------------------------------------------------------ }
{ Toolbar                                                            }
{ ------------------------------------------------------------------ }

procedure TfrmBlocklyQueryBuilder.comboDatabaseChange(Sender: TObject);
begin
  if FUpdating then Exit;
  ScheduleSchemaPush;
end;


procedure TfrmBlocklyQueryBuilder.btnRefreshClick(Sender: TObject);
begin
  if FConnection = nil then Exit;
  UpdateStatus(_('Reading tables and columns ...'));
  Screen.Cursor := crHourGlass;
  try
    ScheduleSchemaPush;
    PushSchema;
  finally
    Screen.Cursor := crDefault;
  end;
end;


procedure TfrmBlocklyQueryBuilder.btnReloadPageClick(Sender: TObject);
begin
  {$IFDEF VQB_WEBVIEW2}
  if FEdge <> nil then begin
    FEdge.Navigate(FileNameToUrl(FIndexFile));
    ScheduleSchemaPush;
    Exit;
  end;
  {$ENDIF}
  OpenInDefaultBrowser;
end;


procedure TfrmBlocklyQueryBuilder.btnSendToEditorClick(Sender: TObject);
begin
  RequestSQLFromPage(False);
end;


procedure TfrmBlocklyQueryBuilder.btnRunClick(Sender: TObject);
begin
  RequestSQLFromPage(True);
end;


procedure TfrmBlocklyQueryBuilder.OpenInDefaultBrowser;
begin
  if FIndexFile = '' then Exit;
  try
    ShellExec(FileNameToUrl(FIndexFile));
    UpdateStatus(_('Opened the block query builder in your browser.'));
  except
    on E: Exception do
      ErrorDialog(E.Message);
  end;
end;


procedure TfrmBlocklyQueryBuilder.btnOpenInBrowserClick(Sender: TObject);
begin
  OpenInDefaultBrowser;
end;


procedure TfrmBlocklyQueryBuilder.btnPasteClipboardClick(Sender: TObject);
var
  SQL: String;
begin
  SQL := Trim(Clipboard.AsText);
  if SQL = '' then begin
    UpdateStatus(_('The clipboard is empty. Press "Copy SQL" in the block query builder first.'));
    Exit;
  end;
  SendSQLToEditor(SQL, False);
end;


end.
