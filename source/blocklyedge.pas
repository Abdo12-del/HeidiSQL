unit blocklyedge;

// Thin wrapper around Delphi's TEdgeBrowser (WebView2), used by the Blockly
// host form to show res/web/blockly-query-builder inside HeidiSQL.
//
// This unit is only compiled when VQB_WEBVIEW2 is defined (see blocklyhost.pas
// for the switch and for the reasons why the dependency is optional).
//
// The wrapper keeps the WebView2 specific API in one single place:
//  - Navigate      : loads the local HTML page
//  - ExecuteScript : pushes the database schema into the page
//  - OnMessage     : receives JSON messages which the page posts with
//                    window.chrome.webview.postMessage()
//
// Nothing here touches the connection or the query engine.

interface

uses
  Winapi.Windows, Winapi.Messages, Winapi.ActiveX, Winapi.WebView2, Winapi.EdgeUtils,
  System.SysUtils, System.Classes, Vcl.Controls, Vcl.Edge;

type
  // Called for every JSON string the page posts to the host
  TBlocklyEdgeMessageEvent = procedure(Sender: TObject; const Json: String) of object;

  TBlocklyEdgeHost = class(TComponent)
  private
    FParent: TWinControl;
    FBrowser: TEdgeBrowser;
    FOnMessage: TBlocklyEdgeMessageEvent;
    FUserDataFolder: String;
    procedure DoWebMessageReceived(Sender: TCustomEdgeBrowser;
      Args: TWebMessageReceivedEventArgs);
  public
    // True when this Windows version supports WebView2 and the Edge WebView2
    // runtime is installed. Checked before a browser gets created, so the form
    // can show a readable message instead of an empty grey area.
    class function RuntimeAvailable: Boolean;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function CreateBrowser(AParent: TWinControl; const AUserDataFolder: String): Boolean;
    procedure Navigate(const AUrl: String);
    function ExecuteScript(const AScript: String): Boolean;
    property Browser: TEdgeBrowser read FBrowser;
    property OnMessage: TBlocklyEdgeMessageEvent read FOnMessage write FOnMessage;
  end;

implementation


class function TBlocklyEdgeHost.RuntimeAvailable: Boolean;
var
  Supported, Installed: Boolean;
begin
  Result := False;
  try
    Supported := IsEdgeSupported;
    Installed := WebView2RuntimeInstalled;
    Result := Supported and Installed;
  except
    on E: Exception do
      // A missing WebView2Loader.dll or a broken runtime installation
      Result := False;
  end;
end;


constructor TBlocklyEdgeHost.Create(AOwner: TComponent);
begin
  inherited;
  FBrowser := nil;
end;


destructor TBlocklyEdgeHost.Destroy;
begin
  // The browser is owned by this component, so it is freed here. Detach the
  // event handler first, a late message must not reach a half-destroyed form.
  if FBrowser <> nil then begin
    try
      FBrowser.OnWebMessageReceived := nil;
    except
      on E: Exception do ;
    end;
  end;
  inherited;
end;


function TBlocklyEdgeHost.CreateBrowser(AParent: TWinControl;
  const AUserDataFolder: String): Boolean;
begin
  Result := False;
  if FBrowser <> nil then begin
    Result := True;
    Exit;
  end;
  if AParent = nil then Exit;
  FParent := AParent;
  FUserDataFolder := AUserDataFolder;
  try
    // Make sure the parent window exists before the browser gets attached
    AParent.HandleNeeded;
    FBrowser := TEdgeBrowser.Create(Self);
    // UserDataFolder must be set before the WebView gets created, which
    // happens when the control receives its first window handle
    if FUserDataFolder <> '' then begin
      ForceDirectories(FUserDataFolder);
      FBrowser.UserDataFolder := FUserDataFolder;
    end;
    FBrowser.Parent := AParent;
    FBrowser.Align := alClient;
    FBrowser.OnWebMessageReceived := DoWebMessageReceived;
    Result := True;
  except
    on E: Exception do begin
      // Missing runtime, missing WebView2Loader.dll or a broken profile folder
      FreeAndNil(FBrowser);
      Result := False;
    end;
  end;
end;


procedure TBlocklyEdgeHost.Navigate(const AUrl: String);
begin
  if (FBrowser = nil) or (AUrl = '') then Exit;
  try
    FBrowser.Navigate(AUrl);
  except
    on E: Exception do ; // Caller checks the page state and shows a message
  end;
end;


function TBlocklyEdgeHost.ExecuteScript(const AScript: String): Boolean;
begin
  Result := False;
  if (FBrowser = nil) or (AScript = '') then Exit;
  try
    FBrowser.ExecuteScript(AScript);
    Result := True;
  except
    on E: Exception do
      // The page may not be ready yet, the schema push is retried by a timer
      Result := False;
  end;
end;


procedure TBlocklyEdgeHost.DoWebMessageReceived(Sender: TCustomEdgeBrowser;
  Args: TWebMessageReceivedEventArgs);
var
  Buffer: PChar;
  Text: String;
begin
  if Args = nil then Exit;
  Buffer := nil;
  if Succeeded(Args.ArgsInterface.TryGetWebMessageAsString(Buffer)) and
    (Buffer <> nil) then begin
    try
      Text := String(Buffer);
    finally
      CoTaskMemFree(Buffer);
    end;
    if Assigned(FOnMessage) then
      FOnMessage(Self, Text);
  end;
end;


end.
