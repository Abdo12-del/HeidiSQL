# Block query builder (Blockly prototype)

A Scratch-like SQL editor built on [Blockly](https://developers.google.com/blockly)
13.5.1. It turns a stack of blocks into engine-aware SQL.

This folder is the page of the block query builder. It runs stand-alone in any
browser, and it is hosted by HeidiSQL through WebView2 - see
`source/blocklyhost.pas` and `Tools > Block query builder` in the menu.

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

## Host protocol

The page talks to the native host through the WebView2 channel. Without a host
it silently falls back to stand-alone mode (copy the SQL manually).

Page -> host, via `window.chrome.webview.postMessage`:

| Message | Meaning |
| --- | --- |
| `{ "type": "ready" }` | the page has loaded, the host may now push the schema |
| `{ "type": "run", "sql": "..." }` | the user pressed "Run query" |
| `{ "type": "sql", "sql": "..." }` | answer to a SQL request of the host |

Host -> page, via `TEdgeBrowser.ExecuteScript`:

```javascript
VQB.setDialect('mysql');                       // mysql, postgres, mssql, sqlite, firebird
VQB.receiveSchema('{"database":"sakila","tables":[{"name":"actor","columns":["actor_id"]}]}');
```

`receiveSchema` accepts the JSON as string or as object. When the database name
changes, the page replaces the demo query by a minimal one for the first table,
so blocks never point at tables which do not exist.

## Three ways to wrap it

### 1. Electron / Tauri shell (new application)

The block editor becomes its own desktop application and the database work has
to be re-implemented in JavaScript or Rust (or bridged to a small server).

* Pro: modern UI, cross-platform, quickest path to a "Scratch for databases" product.
* Con: throws away everything HeidiSQL already solves - 19 connection types,
  SSH tunnels, data grids, export, synchronisation, six database engines.

### 2. WebView2 inside HeidiSQL (implemented, off by default)

`source/blocklyhost.pas` brings this page into a normal VCL form
(`Tools > Block query builder`), `source/blocklyedge.pas` holds the whole
WebView2 code. Delphi 10.4+ ships `TEdgeBrowser` (`Vcl.Edge`), so no third-party
library is needed.

The embedded mode is compiled only when `VQB_WEBVIEW2` is defined. To enable it,
remove the space in the define at the top of `blocklyhost.pas`:

```pascal
{ $DEFINE VQB_WEBVIEW2 }   ->   {$DEFINE VQB_WEBVIEW2}
```

Why it is optional: `Vcl.Edge` links `WebView2Loader.dll` statically. If that
DLL is missing next to `heidisql.exe`, the application does not even start - so
the normal HeidiSQL build must not depend on it.

Requirements for the embedded mode:

* Microsoft Edge WebView2 Evergreen Runtime. Preinstalled on Windows 11 and
  rolled out to Windows 10 by Edge updates; a redistributable installer exists
  for anything older.
* `WebView2Loader.dll` next to `heidisql.exe`, usually found in
  `C:\Program Files (x86)\Embarcadero\Studio\23.0\bin64\`.
* This folder, copied to `out/blockly/` (or to `<install dir>/blockly/`) by
  `build.php` and the InnoSetup script.

Without the define, the same menu item opens the page in the default browser and
offers "Paste SQL from clipboard" - the feature stays usable, nothing else is
carried along.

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
