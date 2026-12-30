# Block query builder (Blockly prototype)

A Scratch-like SQL editor built on [Blockly](https://developers.google.com/blockly)
13.5.1. It turns a stack of blocks into engine-aware SQL.

This folder is a prototype that answers one question: *what would a real Blockly
editor for HeidiSQL look like?* It runs stand-alone in any browser today, and it
is ready to be hosted inside the HeidiSQL window through WebView2.

## Try it

Open `index.html` in a browser, or serve the folder:

```
python -m http.server 8000 --directory res/web/blockly-query-builder
```

Then drag blocks from the toolbox into the workspace. The generated statement
appears at the bottom, and the engine selector changes quoting and the limit
syntax (`LIMIT`, `TOP`, `FIRST`).

## What is inside

| File | Purpose |
| --- | --- |
| `index.html` | Page layout: toolbox, workspace, SQL panel |
| `style.css` | Flat, modern styling of the shell |
| `app.js` | Block definitions, SQL generator, host bridge |
| `vendor/blockly_compressed.js` | Blockly 13.5.1 core (Apache-2.0) |
| `vendor/msg/en.js` | English UI strings of Blockly |
| `vendor/media/` | Blockly icons and sounds |

Vendored on purpose: HeidiSQL ships as a single EXE and has to work offline, so
nothing is loaded from a CDN.

## Supported blocks

* **Tables** - `SELECT ... FROM <table>`
* **Columns** - a column with an optional alias, `COUNT/SUM/AVG/MIN/MAX`, `*`
* **Filters** - `=`, `<>`, `>`, `>=`, `<`, `<=`, `LIKE`, `IN`, `BETWEEN`,
  `IS NULL`, `IS NOT NULL`, each with an `AND`/`OR` prefix
* **Join** - `INNER`/`LEFT`/`RIGHT` join with a free choice of both join columns
* **Sorting** - `ORDER BY ... ASC|DESC`, stackable
* **Grouping** - `GROUP BY ...`, stackable

## Host protocol (for embedding into HeidiSQL)

The page talks to a native host through the WebView2 message channel. Without a
host it silently falls back to stand-alone mode.

Host -> page (`PostWebMessageAsJson`):

```json
{
  "type": "schema",
  "database": "sakila",
  "tables": [
    { "name": "actor", "columns": ["actor_id", "first_name", "last_name"] }
  ]
}
```

Page -> host (`window.chrome.webview.postMessage`):

```json
{ "type": "run", "sql": "SELECT `film`.`title` FROM `film` LIMIT 10" }
```

Anything else the host needs can be added to the same envelope, for example
`{ "type": "insert", "sql": ... }` to push the statement into the query editor
instead of executing it.

## Three ways to wrap it

### 1. Electron / Tauri shell (new application)

The block editor becomes its own desktop application and the database work has
to be re-implemented in JavaScript or Rust (or bridged to a small server).

* Pro: modern UI, cross-platform, quickest path to a "Scratch for databases" product.
* Con: throws away everything HeidiSQL already solves - 19 connection types,
  SSH tunnels, data grids, export, synchronisation, six database engines.

### 2. WebView2 inside HeidiSQL (recommended)

Delphi 10.4+ ships `TEdgeBrowser` (`Vcl.Edge`), which wraps Microsoft Edge
WebView2 - no third-party library needed. The block editor lives in a normal
VCL form, the rest of the application is untouched.

```pascal
uses Vcl.Edge;

// in the form's OnCreate
FEdge := TEdgeBrowser.Create(Self);
FEdge.Parent := Self;
FEdge.Align := alClient;
FEdge.OnWebMessageReceived := EdgeWebMessageReceived;
FEdge.Navigate('file:///' + ExtractFilePath(ParamStr(0)) + 'blockly/index.html');

// push the schema of the active session
FEdge.ExecuteScript('VQB.setSchema(' + SchemaAsJson + ');');

procedure TForm.EdgeWebMessageReceived(Sender: TObject; const Args: TWebMessageReceivedEventArgs);
begin
  // Args.WebMessageAsJson -> "{""type"":""run"",""sql"":""...""}"
end;
```

Requirements:

* Microsoft Edge WebView2 Evergreen Runtime. It is preinstalled on Windows 11
  and rolled out to Windows 10 by Edge updates; a redistributable installer is
  available from Microsoft for anything older.
* `WebView2Loader.dll` next to `heidisql.exe` (it ships with the Delphi
  installation). That would be the only new file in `out/`.
* This folder copied to `out/blockly/` by the deployment script.

### 3. Native VCL blocks (already implemented)

`source/visualquerybuilder.pas` implements the same idea without any browser:
rounded blocks, a category bar, drag and drop, generated SQL. No runtime, no
DLL, nothing to install.

## Known limitations of the prototype

* `AND`/`OR` follow SQL precedence, so a mixed list is evaluated as
  `a OR (b AND c)`. Nested condition groups would need a second level of blocks.
* `IN` expects `1, 2, 3` (or a parenthesised sub query), `BETWEEN` expects
  `1 AND 10`.
* Values are typed into a text field; there is no date picker yet.
* Table aliases and self-joins are not supported yet - the same limitation as
  the native builder.

## Licence

Blockly is licensed under the Apache License 2.0, see
`vendor/LICENSE-blockly.txt`. The glue code in this folder follows the license
of the HeidiSQL repository (GPL).
