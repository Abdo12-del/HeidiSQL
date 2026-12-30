/*
 * HeidiSQL - Blockly query builder (proof of concept)
 *
 * Scratch-like block editor which generates engine aware SQL. The module is
 * split in two halves:
 *   1. block definitions + SQL generator  (pure, testable without a browser)
 *   2. UI wiring                          (only runs when #blocklyDiv exists)
 *
 * The page can be used stand-alone (demo schema, copy the SQL) or embedded
 * into HeidiSQL through WebView2: the host injects the real schema and
 * receives the generated statement, see README.md for the protocol.
 */
(function () {
  'use strict';

  var Blockly = window.Blockly;

  // ------------------------------------------------------------------ schema

  var DEMO_SCHEMA = {
    database: 'sakila',
    tables: [
      { name: 'actor', columns: ['actor_id', 'first_name', 'last_name', 'last_update'] },
      { name: 'film', columns: ['film_id', 'title', 'description', 'release_year', 'rating', 'length'] },
      { name: 'film_actor', columns: ['actor_id', 'film_id', 'last_update'] },
      { name: 'customer', columns: ['customer_id', 'first_name', 'last_name', 'email', 'active'] },
      { name: 'rental', columns: ['rental_id', 'rental_date', 'inventory_id', 'customer_id', 'return_date'] }
    ]
  };

  var schema = DEMO_SCHEMA;
  var dialect = 'mysql';

  function tableNames() {
    return schema.tables.map(function (t) { return t.name; });
  }

  function tableOptions() {
    var names = tableNames();
    if (!names.length) return [['(no table)', '']];
    return names.map(function (n) { return [n, n]; });
  }

  // "table.column" pairs of every table, used by the column dropdowns
  function columnOptions(withStar) {
    var out = [];
    if (withStar) out.push(['*', '*']);
    schema.tables.forEach(function (t) {
      t.columns.forEach(function (c) {
        out.push([t.name + '.' + c, t.name + '.' + c]);
      });
    });
    if (!out.length) out.push(['(no column)', '']);
    return out;
  }

  // ------------------------------------------------------------------ quoting

  function quoteIdent(name) {
    if (name === '*') return '*';
    if (!name) return '';
    switch (dialect) {
      case 'mysql':
        return '`' + String(name).replace(/`/g, '``') + '`';
      case 'mssql':
        return '[' + String(name).replace(/]/g, ']]') + ']';
      default:
        return '"' + String(name).replace(/"/g, '""') + '"';
    }
  }

  function quoteColumn(ref) {
    if (!ref || ref === '*') return '*';
    var parts = String(ref).split('.');
    if (parts.length === 1) return quoteIdent(parts[0]);
    return quoteIdent(parts[0]) + '.' + quoteIdent(parts[1]);
  }

  function isNumber(text) {
    return /^[-+]?\d+(\.\d+)?$/.test(text);
  }

  function looksLikeExpression(text) {
    if (!text) return false;
    if (/^['"]/.test(text)) return true;
    if (/^\(.*\)$/.test(text)) return true;
    if (/^[A-Za-z_][A-Za-z0-9_]*\s*\(.*\)$/.test(text)) return true;
    return false;
  }

  function formatValue(value, operator) {
    var v = String(value == null ? '' : value).trim();
    if (operator === 'IS NULL' || operator === 'IS NOT NULL') return '';

    if (operator === 'IN') {
      if (v.charAt(0) === '(') return v;
      return v.split(',').map(function (part) {
        return formatValue(part, '=');
      }).join(', ');
    }
    if (operator === 'BETWEEN') {
      var m = v.split(/\s+AND\s+/i);
      if (m.length === 2) return formatValue(m[0], '=') + ' AND ' + formatValue(m[1], '=');
    }
    if (!v) return 'NULL';
    if (/^(NULL|TRUE|FALSE)$/i.test(v)) return v.toUpperCase();
    if (isNumber(v)) return v;
    if (looksLikeExpression(v)) return v;
    return "'" + v.replace(/'/g, "''") + "'";
  }

  // ------------------------------------------------------------------ blocks

  var COLOURS = {
    query: '#4C97FF',
    column: '#FF6680',
    filter: '#FFAB19',
    order: '#CF63CF',
    group: '#59C059',
    limit: '#0FBD8C',
    join: '#9966FF'
  };

  function defineBlocks() {
    var B = Blockly.Blocks;

    // The whole query
    B['vqb_query'] = {
      init: function () {
        this.appendDummyInput().appendField('SELECT');
        this.appendStatementInput('COLUMNS');
        this.appendDummyInput()
          .appendField('FROM')
          .appendField(new Blockly.FieldDropdown(tableOptions), 'TABLE');
        this.appendStatementInput('JOINS').appendField('JOIN');
        this.appendStatementInput('WHERE').appendField('WHERE');
        this.appendStatementInput('GROUP').appendField('GROUP BY');
        this.appendStatementInput('ORDER').appendField('ORDER BY');
        this.appendDummyInput()
          .appendField('LIMIT')
          .appendField(new Blockly.FieldTextInput(''), 'LIMIT');
        this.setColour(COLOURS.query);
        this.setDeletable(false);
        this.setTooltip('Drag blocks into the empty slots to build the statement.');
      }
    };

    // One entry of the SELECT list
    B['vqb_column'] = {
      init: function () {
        this.appendDummyInput()
          .appendField(new Blockly.FieldDropdown(columnOptions), 'COL')
          .appendField('as')
          .appendField(new Blockly.FieldTextInput(''), 'ALIAS');
        this.setPreviousStatement(true);
        this.setNextStatement(true);
        this.setColour(COLOURS.column);
        this.setTooltip('A column of the result.');
      }
    };

    B['vqb_star'] = {
      init: function () {
        this.appendDummyInput().appendField('all columns   (*)');
        this.setPreviousStatement(true);
        this.setNextStatement(true);
        this.setColour(COLOURS.column);
      }
    };

    // COUNT(..), SUM(..), AVG(..), MIN(..), MAX(..)
    B['vqb_aggregate'] = {
      init: function () {
        this.appendDummyInput()
          .appendField(new Blockly.FieldDropdown([
            ['COUNT', 'COUNT'], ['SUM', 'SUM'], ['AVG', 'AVG'], ['MIN', 'MIN'], ['MAX', 'MAX']
          ]), 'FN')
          .appendField('of')
          .appendField(new Blockly.FieldDropdown(function () { return columnOptions(true); }), 'COL')
          .appendField('as')
          .appendField(new Blockly.FieldTextInput(''), 'ALIAS');
        this.setPreviousStatement(true);
        this.setNextStatement(true);
        this.setColour(COLOURS.column);
        this.setTooltip('Aggregate function over a column.');
      }
    };

    // WHERE condition
    B['vqb_where'] = {
      init: function () {
        this.appendDummyInput()
          .appendField(new Blockly.FieldDropdown([['AND', 'AND'], ['OR', 'OR']]), 'LOGIC')
          .appendField(new Blockly.FieldDropdown(columnOptions), 'COL')
          .appendField(new Blockly.FieldDropdown([
            ['=', '='], ['<>', '<>'], ['>', '>'], ['>=', '>='], ['<', '<'], ['<=', '<='],
            ['LIKE', 'LIKE'], ['IN', 'IN'], ['BETWEEN', 'BETWEEN'],
            ['IS NULL', 'IS NULL'], ['IS NOT NULL', 'IS NOT NULL']
          ]), 'OP')
          .appendField(new Blockly.FieldTextInput(''), 'VALUE');
        this.setPreviousStatement(true);
        this.setNextStatement(true);
        this.setColour(COLOURS.filter);
        this.setTooltip('A condition. Type 1,2,3 for IN, or 1 AND 10 for BETWEEN.');
      }
    };

    // JOIN
    B['vqb_join'] = {
      init: function () {
        this.appendDummyInput()
          .appendField(new Blockly.FieldDropdown([
            ['INNER', 'INNER'], ['LEFT', 'LEFT'], ['RIGHT', 'RIGHT']
          ]), 'TYPE')
          .appendField('JOIN')
          .appendField(new Blockly.FieldDropdown(tableOptions), 'TABLE')
          .appendField('ON')
          .appendField(new Blockly.FieldDropdown(columnOptions), 'LEFT')
          .appendField('=')
          .appendField(new Blockly.FieldDropdown(columnOptions), 'RIGHT');
        this.setPreviousStatement(true);
        this.setNextStatement(true);
        this.setColour(COLOURS.join);
        this.setTooltip('Combine the query with another table.');
      }
    };

    // ORDER BY entry
    B['vqb_order'] = {
      init: function () {
        this.appendDummyInput()
          .appendField(new Blockly.FieldDropdown(columnOptions), 'COL')
          .appendField(new Blockly.FieldDropdown([['ASC', 'ASC'], ['DESC', 'DESC']]), 'DIR');
        this.setPreviousStatement(true);
        this.setNextStatement(true);
        this.setColour(COLOURS.order);
        this.setTooltip('Sorting of the result.');
      }
    };

    // GROUP BY entry
    B['vqb_group'] = {
      init: function () {
        this.appendDummyInput().appendField(new Blockly.FieldDropdown(columnOptions), 'COL');
        this.setPreviousStatement(true);
        this.setNextStatement(true);
        this.setColour(COLOURS.group);
        this.setTooltip('Group the result by a column.');
      }
    };
  }

  // ------------------------------------------------------------------ generator

  function linesOf(code) {
    return String(code || '')
      .split('\n')
      .map(function (line) { return line.trim(); })
      .filter(function (line) { return line.length > 0; });
  }

  function createGenerator() {
    var gen = new Blockly.Generator('SQL');

    gen.forBlock = {};

    gen.init = function () {};
    gen.finish = function (code) {
      return String(code || '').trim();
    };
    gen.scrub_ = function (block, code, thisOnly) {
      if (!block) return '';
      var next = block.nextConnection && block.nextConnection.targetBlock();
      var nextCode = thisOnly ? '' : this.blockToCode(next);
      return code + (nextCode || '');
    };

    gen.forBlock['vqb_column'] = function (block) {
      var alias = String(block.getFieldValue('ALIAS') || '').trim();
      var code = quoteColumn(block.getFieldValue('COL'));
      if (alias) code += ' AS ' + quoteIdent(alias);
      return code + '\n';
    };

    gen.forBlock['vqb_star'] = function () {
      return '*\n';
    };

    gen.forBlock['vqb_aggregate'] = function (block) {
      var alias = String(block.getFieldValue('ALIAS') || '').trim();
      var code = block.getFieldValue('FN') + '(' + quoteColumn(block.getFieldValue('COL')) + ')';
      if (alias) code += ' AS ' + quoteIdent(alias);
      return code + '\n';
    };

    gen.forBlock['vqb_where'] = function (block) {
      var op = block.getFieldValue('OP');
      var code = block.getFieldValue('LOGIC') + ' ' + quoteColumn(block.getFieldValue('COL')) + ' ' + op;
      if (op !== 'IS NULL' && op !== 'IS NOT NULL') {
        var value = formatValue(block.getFieldValue('VALUE'), op);
        if (op === 'IN' && value.charAt(0) !== '(') value = '(' + value + ')';
        if (value) code += ' ' + value;
      }
      return code + '\n';
    };

    gen.forBlock['vqb_join'] = function (block) {
      return block.getFieldValue('TYPE') + ' JOIN ' + quoteIdent(block.getFieldValue('TABLE')) +
        ' ON ' + quoteColumn(block.getFieldValue('LEFT')) +
        ' = ' + quoteColumn(block.getFieldValue('RIGHT')) + '\n';
    };

    gen.forBlock['vqb_order'] = function (block) {
      return quoteColumn(block.getFieldValue('COL')) + ' ' + block.getFieldValue('DIR') + '\n';
    };

    gen.forBlock['vqb_group'] = function (block) {
      return quoteColumn(block.getFieldValue('COL')) + '\n';
    };

    gen.forBlock['vqb_query'] = function (block) {
      var table = block.getFieldValue('TABLE');
      if (!table) return '-- choose a table in the FROM field';

      var columns = linesOf(gen.statementToCode(block, 'COLUMNS'));
      var joins = linesOf(gen.statementToCode(block, 'JOINS'));
      var where = linesOf(gen.statementToCode(block, 'WHERE'));
      var group = linesOf(gen.statementToCode(block, 'GROUP'));
      var order = linesOf(gen.statementToCode(block, 'ORDER'));
      var limit = String(block.getFieldValue('LIMIT') || '').trim();

      var out = [];
      var prefix = '';
      if (limit && dialect === 'mssql') {
        prefix = 'TOP ' + limit + ' ';
      } else if (limit && dialect === 'firebird') {
        prefix = 'FIRST ' + limit + ' ';
      }

      out.push('SELECT ' + prefix);
      out.push('  ' + (columns.length ? columns.join(',\n  ') : '*'));
      out.push('FROM ' + quoteIdent(table));
      joins.forEach(function (join) { out.push(join); });

      if (where.length) {
        where[0] = where[0].replace(/^(AND|OR)\s+/i, '');
        out.push('WHERE ' + where[0]);
        for (var i = 1; i < where.length; i++) out.push('  ' + where[i]);
      }
      if (group.length) out.push('GROUP BY ' + group.join(', '));
      if (order.length) out.push('ORDER BY ' + order.join(', '));
      if (limit && !prefix) out.push('LIMIT ' + limit);

      return out.join('\n');
    };

    return gen;
  }

  var generator = createGenerator();

  function sqlFromWorkspace(workspace) {
    try {
      return generator.workspaceToCode(workspace) || '';
    } catch (err) {
      return '-- ' + err.message;
    }
  }

  // ------------------------------------------------------------------ example

  function loadExample(workspace) {
    workspace.clear();
    var query = workspace.newBlock('vqb_query');
    query.setFieldValue('film', 'TABLE');
    query.setFieldValue('10', 'LIMIT');
    query.initSvg();
    query.render();
    query.moveBy(40, 40);

    var col1 = workspace.newBlock('vqb_column');
    col1.setFieldValue('film.title', 'COL');
    col1.initSvg(); col1.render();

    var col2 = workspace.newBlock('vqb_aggregate');
    col2.setFieldValue('COUNT', 'FN');
    col2.setFieldValue('film_actor.actor_id', 'COL');
    col2.setFieldValue('actors', 'ALIAS');
    col2.initSvg(); col2.render();

    query.getInput('COLUMNS').connection.connect(col1.previousConnection);
    col1.nextConnection.connect(col2.previousConnection);

    var join = workspace.newBlock('vqb_join');
    join.setFieldValue('LEFT', 'TYPE');
    join.setFieldValue('film_actor', 'TABLE');
    join.setFieldValue('film.film_id', 'LEFT');
    join.setFieldValue('film_actor.film_id', 'RIGHT');
    join.initSvg(); join.render();
    query.getInput('JOINS').connection.connect(join.previousConnection);

    var where = workspace.newBlock('vqb_where');
    where.setFieldValue('film.rating', 'COL');
    where.setFieldValue('=', 'OP');
    where.setFieldValue('PG', 'VALUE');
    where.initSvg(); where.render();
    query.getInput('WHERE').connection.connect(where.previousConnection);

    var order = workspace.newBlock('vqb_order');
    order.setFieldValue('film.title', 'COL');
    order.setFieldValue('ASC', 'DIR');
    order.initSvg(); order.render();
    query.getInput('ORDER').connection.connect(order.previousConnection);
  }

  // ------------------------------------------------------------------ bridge

  var hostBridge = {
    available: function () {
      return !!(window.chrome && window.chrome.webview && window.chrome.webview.postMessage);
    },
    send: function (message) {
      if (!hostBridge.available()) return false;
      try {
        window.chrome.webview.postMessage(JSON.stringify(message));
        return true;
      } catch (err) {
        return false;
      }
    }
  };

  function setSchema(next) {
    if (!next || !next.tables) return;
    schema = next;
    if (window.__vqbWorkspace) {
      refreshDropdowns(window.__vqbWorkspace);
      generate();
    }
  }

  function refreshDropdowns(workspace) {
    var blocks = workspace.getAllBlocks(false);
    for (var i = 0; i < blocks.length; i++) {
      var block = blocks[i];
      ['TABLE'].forEach(function (name) {
        var field = block.getField(name);
        if (field && field.setOptions) field.setOptions(tableOptions());
      });
      ['COL', 'LEFT', 'RIGHT'].forEach(function (name) {
        var field = block.getField(name);
        if (field && field.setOptions) field.setOptions(columnOptions(name === 'COL' && block.type === 'vqb_aggregate'));
      });
    }
  }

  // ------------------------------------------------------------------ UI

  var workspace = null;
  var sqlBox = null;
  var statusLabel = null;

  function generate() {
    var sql = sqlFromWorkspace(workspace);
    if (sqlBox) {
      sqlBox.textContent = sql + (sql ? ';' : '');
    }
    return sql;
  }

  function setStatus(text) {
    if (statusLabel) {
      statusLabel.textContent = text;
      statusLabel.style.opacity = '1';
      window.setTimeout(function () { statusLabel.style.opacity = '0.55'; }, 2500);
    }
  }

  function initUi() {
    var container = document.getElementById('blocklyDiv');
    if (!container || !Blockly) return;

    defineBlocks();

    var toolbox = {
      kind: 'categoryToolbox',
      contents: [
        {
          kind: 'category', name: 'Tables', colour: COLOURS.query,
          contents: [{ kind: 'block', type: 'vqb_query' }]
        },
        {
          kind: 'category', name: 'Columns', colour: COLOURS.column,
          contents: [
            { kind: 'block', type: 'vqb_column' },
            { kind: 'block', type: 'vqb_aggregate' },
            { kind: 'block', type: 'vqb_star' }
          ]
        },
        {
          kind: 'category', name: 'Filters', colour: COLOURS.filter,
          contents: [{ kind: 'block', type: 'vqb_where' }]
        },
        {
          kind: 'category', name: 'Join', colour: COLOURS.join,
          contents: [{ kind: 'block', type: 'vqb_join' }]
        },
        {
          kind: 'category', name: 'Sorting', colour: COLOURS.order,
          contents: [{ kind: 'block', type: 'vqb_order' }]
        },
        {
          kind: 'category', name: 'Grouping', colour: COLOURS.group,
          contents: [{ kind: 'block', type: 'vqb_group' }]
        }
      ]
    };

    workspace = Blockly.inject(container, {
      toolbox: toolbox,
      renderer: 'zelos',
      grid: { spacing: 24, length: 3, colour: '#e2e2e2', snap: true },
      zoom: { controls: true, wheel: true, startScale: 0.9, maxScale: 2.5, minScale: 0.4 },
      move: { scrollbars: true, drag: true, wheel: true },
      trashcan: true,
      sounds: false
    });
    window.__vqbWorkspace = workspace;

    sqlBox = document.getElementById('sql');
    statusLabel = document.getElementById('status');

    workspace.addChangeListener(function (event) {
      if (event.isUiEvent) return;
      generate();
    });

    document.getElementById('dialect').addEventListener('change', function (e) {
      dialect = e.target.value;
      generate();
      setStatus('Engine: ' + e.target.options[e.target.selectedIndex].text);
    });

    document.getElementById('btnExample').addEventListener('click', function () {
      loadExample(workspace);
      generate();
    });

    document.getElementById('btnCopy').addEventListener('click', function () {
      var sql = generate();
      if (!sql) return;
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(sql).then(function () {
          setStatus('SQL copied');
        });
      } else {
        setStatus('Clipboard not available');
      }
    });

    document.getElementById('btnRun').addEventListener('click', function () {
      var sql = generate();
      if (!sql) return;
      if (hostBridge.send({ type: 'run', sql: sql })) {
        setStatus('Query sent to HeidiSQL');
      } else {
        setStatus('Stand-alone mode: use Copy SQL');
      }
    });

    loadExample(workspace);
    generate();
  }

  // Schema may be pushed by the Delphi/WebView2 host
  if (window.chrome && window.chrome.webview && window.chrome.webview.addEventListener) {
    window.chrome.webview.addEventListener('message', function (event) {
      var message = event.data;
      if (typeof message === 'string') {
        try { message = JSON.parse(message); } catch (err) { return; }
      }
      if (!message || !message.type) return;
      if (message.type === 'schema') {
        setSchema(message);
        var info = document.getElementById('connInfo');
        if (info) info.textContent = (message.database || '') + ' (' + message.tables.length + ' tables)';
      }
    });
  }

  window.VQB = {
    setSchema: setSchema,
    setDialect: function (value) { dialect = value; },
    getSQL: function () { return workspace ? sqlFromWorkspace(workspace) : ''; },
    generate: function () { return generate(); },
    loadExample: function () { if (workspace) { loadExample(workspace); generate(); } },
    defineBlocks: defineBlocks,
    generator: generator,
    schema: function () { return schema; }
  };

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', initUi);
  } else {
    initUi();
  }
})();
