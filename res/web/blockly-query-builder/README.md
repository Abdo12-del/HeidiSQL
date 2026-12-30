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

### 2. WebView2 inside HeidiSQL (implemented, enabled automatically when possible)

`source/blocklyhost.pas` brings this page into a normal VCL form
(`Tools > Block query builder`), `source/blocklyedge.pas` holds the whole
WebView2 code. Delphi 10.4+ ships `TEdgeBrowser` (`Vcl.Edge`), so no third-party
library is needed.

The embedded mode needs `VQB_WEBVIEW2` to be defined, and it needs
`WebView2Loader.dll` next to `heidisql.exe` - `Vcl.Edge` links that DLL when the
process starts, so a build which defines `VQB_WEBVIEW2` must also deploy it.

`build.php` decides that automatically, which is why no build can break:

1. it looks for `WebView2Loader.dll` in
   `<Studio>\Redist\win64\`, `<Studio>\Redist\win32\`, `<Studio>\bin64\` and
   `extra/` (the `Redist` folder is filled by the **EdgeView2 SDK** package of the
   GetIt package manager, `Tools > GetIt Package Manager > "EdgeView2"`),
2. found -> `-DVQB_WEBVIEW2` is passed to `dcc64` and the DLL is copied to
   `out/`, so the resulting `heidisql64.exe` can start,
3. not found -> the build stays in browser mode; nothing references the DLL.

For an IDE build, add `VQB_WEBVIEW2` to the project's conditional defines and
copy the DLL next to the executable (Embarcadero's documented post-build event).

Runtime requirements of the end user:

* Microsoft Edge WebView2 Evergreen Runtime. Preinstalled on Windows 11 and
  rolled out to Windows 10 by Edge updates; a redistributable bootstrapper
  exists for anything older. If it is missing, the form says so and offers
  "Open in browser" instead of showing an empty area.
* This folder, copied to `out/blockly/` (or `<install dir>/blockly/`) - done by
  `build.php`, shipped by the InnoSetup script.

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
