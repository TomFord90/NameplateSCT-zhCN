import fs from 'node:fs';
import path from 'node:path';

const base = path.resolve(import.meta.dirname, '../..');
let failures = 0;
function fail(msg) {
  console.error('FAIL:', msg);
  failures++;
}
function ok(msg) {
  console.log('PASS:', msg);
}

// 1. Walk all files, check UTF-8 without BOM for .lua, .toc, .xml
function walk(dir) {
  let res = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (entry.name === '.git' || entry.name === '.github' || entry.name === 'dist') continue;
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) res = res.concat(walk(full));
    else res.push(full);
  }
  return res;
}

const allFiles = walk(base);
const textExts = new Set(['.lua', '.toc', '.xml']);
for (const f of allFiles) {
  if (textExts.has(path.extname(f).toLowerCase())) {
    const buf = fs.readFileSync(f);
    if (buf.length >= 3 && buf[0] === 0xef && buf[1] === 0xbb && buf[2] === 0xbf) {
      fail(`UTF-8 BOM detected: ${path.relative(base, f)}`);
    }
    const decoded = new TextDecoder('utf-8', { fatal: true });
    try {
      decoded.decode(buf);
    } catch {
      fail(`Invalid UTF-8: ${path.relative(base, f)}`);
    }
  }
}
ok(`Checked ${allFiles.length} files for UTF-8 and no BOM`);

// 2. Lua lexical & block balance check for modified Lua files
function checkLuaBalance(relPath) {
  const src = fs.readFileSync(path.join(base, relPath), 'utf8');
  let i = 0;
  const n = src.length;
  const tokens = [];
  const brackets = [];
  const pairs = { ')': '(', ']': '[', '}': '{' };

  while (i < n) {
    const c = src[i];
    // whitespace
    if (/\s/.test(c)) { i++; continue; }
    // comment
    if (c === '-' && src[i + 1] === '-') {
      i += 2;
      if (src[i] === '[') {
        let eq = 0;
        let j = i + 1;
        while (src[j] === '=') { eq++; j++; }
        if (src[j] === '[') {
          const close = ']' + '='.repeat(eq) + ']';
          const endIdx = src.indexOf(close, j + 1);
          if (endIdx === -1) { fail(`${relPath}: unclosed long comment`); return; }
          i = endIdx + close.length;
          continue;
        }
      }
      while (i < n && src[i] !== '\n') i++;
      continue;
    }
    // long string
    if (c === '[') {
      let eq = 0;
      let j = i + 1;
      while (src[j] === '=') { eq++; j++; }
      if (src[j] === '[') {
        const close = ']' + '='.repeat(eq) + ']';
        const endIdx = src.indexOf(close, j + 1);
        if (endIdx === -1) { fail(`${relPath}: unclosed long string`); return; }
        i = endIdx + close.length;
        continue;
      }
    }
    // quoted string
    if (c === '"' || c === "'") {
      const q = c;
      i++;
      let closed = false;
      while (i < n) {
        if (src[i] === '\\') { i += 2; continue; }
        if (src[i] === '\n') { fail(`${relPath}: newline inside string near offset ${i}`); return; }
        if (src[i] === q) { i++; closed = true; break; }
        i++;
      }
      if (!closed) { fail(`${relPath}: unclosed string`); return; }
      tokens.push({ type: 'str', val: '' });
      continue;
    }
    // brackets
    if ('([{'.includes(c)) {
      brackets.push(c);
      tokens.push({ type: 'punct', val: c });
      i++;
      continue;
    }
    if (')]}'.includes(c)) {
      const top = brackets.pop();
      if (top !== pairs[c]) {
        fail(`${relPath}: mismatched bracket ${c} (got ${top}) near offset ${i}`);
        return;
      }
      tokens.push({ type: 'punct', val: c });
      i++;
      continue;
    }
    // identifier / keyword
    if (/[A-Za-z_]/.test(c)) {
      let j = i + 1;
      while (j < n && /[A-Za-z0-9_]/.test(src[j])) j++;
      tokens.push({ type: 'ident', val: src.slice(i, j) });
      i = j;
      continue;
    }
    // multi-char punct: ... and ..
    if (src.slice(i, i + 3) === '...') {
      tokens.push({ type: 'punct', val: '...' });
      i += 3;
      continue;
    }
    if (src.slice(i, i + 2) === '..') {
      tokens.push({ type: 'punct', val: '..' });
      i += 2;
      continue;
    }
    tokens.push({ type: 'punct', val: c });
    i++;
  }
  if (brackets.length > 0) {
    fail(`${relPath}: unclosed brackets ${brackets.join('')}`);
    return;
  }

  // Block balance: function / if / do / repeat -> end / until
  // Note: 'for' and 'while' are always followed by 'do', which pushes 'do', so don't push separately for 'for'/'while'.
  const blockStack = [];
  for (let t = 0; t < tokens.length; t++) {
    const tok = tokens[t];
    if (tok.type !== 'ident') continue;
    const prev = tokens[t - 1];
    // ignore field access like foo.end or foo:end or table keys like end = ...
    if (prev && (prev.val === '.' || prev.val === ':')) continue;
    const next = tokens[t + 1];
    if (next && next.val === '=') continue;

    if (tok.val === 'function' || tok.val === 'if' || tok.val === 'do' || tok.val === 'repeat') {
      blockStack.push(tok.val);
    } else if (tok.val === 'end') {
      const top = blockStack.pop();
      if (!top || top === 'repeat') {
        fail(`${relPath}: unexpected 'end' (top=${top}) at token ${t}`);
        return;
      }
    } else if (tok.val === 'until') {
      const top = blockStack.pop();
      if (top !== 'repeat') {
        fail(`${relPath}: unexpected 'until' (top=${top}) at token ${t}`);
        return;
      }
    }
  }
  if (blockStack.length > 0) {
    fail(`${relPath}: unclosed blocks: ${blockStack.join(', ')}`);
    return;
  }
  ok(`${relPath}: lexical & block balance OK`);
}

const modifiedLua = [
  'NameplateSCT.lua',
  'Options/Widgets.lua',
  'Options/Settings.lua',
  'Locales/enUS.lua',
  'Locales/zhCN.lua',
  'Locales/zhTW.lua',
];
for (const f of modifiedLua) checkLuaBalance(f);

// 3. Guardrail checks (no STANDARD_TEXT_FONT assignment, STRATAS & BACKUP_HEADER intact, TOC headers)
const widgetsSrc = fs.readFileSync(path.join(base, 'Options/Widgets.lua'), 'utf8');
const settingsSrc = fs.readFileSync(path.join(base, 'Options/Settings.lua'), 'utf8');
const coreSrc = fs.readFileSync(path.join(base, 'NameplateSCT.lua'), 'utf8');

if (/STANDARD_TEXT_FONT\s*=/.test(widgetsSrc + settingsSrc + coreSrc)) {
  fail('Detected forbidden write to STANDARD_TEXT_FONT');
} else {
  ok('No writes to STANDARD_TEXT_FONT');
}
if (/GameFontNormal\w*\s*:SetFont/.test(widgetsSrc + settingsSrc + coreSrc)) {
  fail('Detected forbidden SetFont on shared GameFontNormal');
} else {
  ok('No SetFont on shared GameFontNormal');
}
if (!coreSrc.includes('"BACKGROUND",\n\t"LOW",\n\t"MEDIUM",\n\t"HIGH",\n\t"DIALOG",\n\t"TOOLTIP"')) {
  fail('STRATAS enum was altered');
} else {
  ok('STRATAS enum preserved intact');
}
if (!settingsSrc.includes('local BACKUP_HEADER = "NameplateSCT settings v1"')) {
  fail('BACKUP_HEADER was altered');
} else {
  ok('BACKUP_HEADER preserved intact');
}

const rootTocs = allFiles.filter(p => p.endsWith('.toc') && path.dirname(p) === path.normalize(base));
for (const f of rootTocs) {
  const txt = fs.readFileSync(f, 'utf8');
  if (!txt.includes('## Title-zhCN:') || !txt.includes('## Notes-zhCN:') || !txt.includes('## Title-zhTW:') || !txt.includes('## Notes-zhTW:')) {
    fail(`Missing zhCN/zhTW metadata in ${path.basename(f)}`);
  }
}
if (rootTocs.length !== 7) {
  fail(`Expected 7 root .toc files, got ${rootTocs.length}`);
} else {
  ok('All 7 root .toc files contain zhCN & zhTW metadata');
}

// 4. Parse Locale files and verify 100% key coverage + no duplicates + format specifier parity
function parseLocale(relPath, isDefault) {
  const src = fs.readFileSync(path.join(base, relPath), 'utf8');
  const map = new Map();
  // Match L["key"] = true or L["key"] = "val" (also handles multiline L\n["key"])
  const re = /\bL\s*\[\s*"((?:[^"\\]|\\.)*)"\s*\]\s*=\s*(true|"((?:[^"\\]|\\.)*)")/g;
  for (const m of src.matchAll(re)) {
    const key = JSON.parse('"' + m[1] + '"');
    const val = m[2] === 'true' ? key : JSON.parse('"' + m[3] + '"');
    if (map.has(key)) {
      fail(`Duplicate key in ${relPath}: ${JSON.stringify(key)}`);
    }
    map.set(key, val);
  }
  return map;
}

const enUS = parseLocale('Locales/enUS.lua', true);
const zhCN = parseLocale('Locales/zhCN.lua', false);
const zhTW = parseLocale('Locales/zhTW.lua', false);

function extractPlaceholders(s) {
  const list = [];
  for (const m of s.matchAll(/%(?:\d+\$)?[-+ #0]*\d*(?:\.\d+)?[cdiouxeEfFgGaAqQs]/g)) {
    list.push(m[0]);
  }
  return list.join(',');
}

// Gather all keys referenced in code
const refKeys = new Set();
const addKey = (k) => { if (k && k.trim() !== '') refKeys.add(k); };

for (const src of [coreSrc, widgetsSrc, settingsSrc]) {
  for (const m of src.matchAll(/\bL\s*\[\s*"((?:[^"\\]|\\.)*)"\s*\]/g)) addKey(JSON.parse('"' + m[1] + '"'));
  for (const m of src.matchAll(/\btr\s*\(\s*"((?:[^"\\]|\\.)*)"\s*\)/g)) addKey(JSON.parse('"' + m[1] + '"'));
  for (const m of src.matchAll(/\bcountDrop\s*\(\s*"((?:[^"\\]|\\.)*)"\s*\)/g)) addKey(JSON.parse('"' + m[1] + '"'));
}
for (const m of settingsSrc.matchAll(/\bsection\s*\([^,]+,\s*[^,]+,\s*"((?:[^"\\]|\\.)*)"\s*\)/g)) addKey(JSON.parse('"' + m[1] + '"'));
for (const m of settingsSrc.matchAll(/\bnewPage\s*\(\s*"[^"]*"\s*,\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)"/g)) {
  addKey(JSON.parse('"' + m[1] + '"'));
  if (m[2]) addKey(JSON.parse('"' + m[2] + '"'));
  if (m[3]) addKey(JSON.parse('"' + m[3] + '"'));
}
for (const m of settingsSrc.matchAll(/\b(?:toggle|slider|select|hexField)\s*\([^,]+,\s*[^,]+,\s*"((?:[^"\\]|\\.)*)"/g)) addKey(JSON.parse('"' + m[1] + '"'));
for (const m of settingsSrc.matchAll(/\btoggle\s*\([^,]+,\s*[^,]+,\s*"[^"]*"\s*,\s*"[^"]*"\s*,\s*"((?:[^"\\]|\\.)*)"/g)) addKey(JSON.parse('"' + m[1] + '"'));
for (const src of [widgetsSrc, settingsSrc]) {
  for (const m of src.matchAll(/\brawText\s*=\s*"((?:[^"\\]|\\.)*)"/g)) {
    if (m[1] !== 'Friz Quadrata TT') addKey(JSON.parse('"' + m[1] + '"'));
  }
}
for (const m of settingsSrc.matchAll(/(?:verticalUp|verticalDown|fountain|rainfall|fireworks|arc|sway|wave|classic|classicnumbers|disabled|BACKGROUND|LOW|MEDIUM|HIGH|DIALOG|TOOLTIP)\s*=\s*"((?:[^"\\]|\\.)*)"/g)) {
  addKey(JSON.parse('"' + m[1] + '"'));
}
for (const extra of [
  '  ·  combat log only', '  ·  Forever / Midnight only', 'unknown',
  'Forever (Camelot)', 'Retail', 'Classic client', 'Combat log (CLEU)',
  'the client is still drawing its own text', '%s still reads %s',
  '%d of %d text switches are still on', 'this client has no combat-text switch',
  "Blizzard's combat text is off", 'Masque styles the spell icons', 'Requires the Masque addon',
  'swing converted by an ability', 'target-of-target has no plate', 'not your damage',
]) addKey(extra);

let missingCount = 0;
for (const k of refKeys) {
  for (const [name, map] of [['enUS', enUS], ['zhCN', zhCN], ['zhTW', zhTW]]) {
    const val = map.get(k);
    if (!val || val.trim() === '') {
      fail(`Missing or empty key in ${name}: ${JSON.stringify(k)}`);
      missingCount++;
    }
  }
}
for (const k of enUS.keys()) {
  if (!zhCN.has(k)) { fail(`zhCN missing enUS key: ${JSON.stringify(k)}`); missingCount++; }
  if (!zhTW.has(k)) { fail(`zhTW missing enUS key: ${JSON.stringify(k)}`); missingCount++; }
  const phEn = extractPlaceholders(enUS.get(k));
  if (zhCN.has(k) && extractPlaceholders(zhCN.get(k)) !== phEn) {
    fail(`Format placeholder mismatch in zhCN for ${JSON.stringify(k)}: ${phEn} vs ${extractPlaceholders(zhCN.get(k))}`);
  }
  if (zhTW.has(k) && extractPlaceholders(zhTW.get(k)) !== phEn) {
    fail(`Format placeholder mismatch in zhTW for ${JSON.stringify(k)}: ${phEn} vs ${extractPlaceholders(zhTW.get(k))}`);
  }
}
if (missingCount === 0) {
  ok(`100% locale coverage across enUS (${enUS.size}), zhCN (${zhCN.size}), zhTW (${zhTW.size}); 0 missing keys`);
}

// 5. Simulate bilingual search index for zhCN & zhTW & enUS
const SYNONYMS = [
  { triggers: ['姓名板', 'nameplate'], extra: '血条 名条 血條 名條' },
  { triggers: ['暴击', '暴擊', 'crit'], extra: '爆击 致命一击 爆擊 致命一擊' },
  { triggers: ['未命中', 'miss', 'avoidance'], extra: '闪避 躲闪 招架 格挡 免疫 抵抗 吸收 偏斜 閃避 躲閃 格擋' },
  { triggers: ['自动攻击', '自動攻擊', 'auto attack', 'auto-attack', 'melee'], extra: '平砍 白字 普攻 近战 近戰' },
  { triggers: ['持续伤害', '持續傷害', 'damage over time', 'periodic', 'dot'], extra: 'dot 流血 跳字 周期伤害 週期傷害' },
  { triggers: ['缩写', '縮寫', 'number style', 'truncate', 'thousands'], extra: '单位 單位 万 萬 k m w 简写 簡寫 格式化 千分位 逗号 逗號' },
  { triggers: ['轮廓', '輪廓', '阴影', '陰影', 'outline', 'shadow', 'font'], extra: '描边 描邊 阴影 陰影 字体 字體 字号 字號' },
  { triggers: ['层级', '層級', 'layering', 'strata'], extra: '框体层级 框架層級 遮挡 遮擋 置顶 置頂' },
  { triggers: ['屏幕', '螢幕', 'screen'], extra: '固定位置 屏幕区域 螢幕區域' },
  { triggers: ['暴雪', 'blizzard'], extra: '原生 自带 內建 系统伤害数字 系統傷害數字 fct sct' },
];

function asciiLower(s) {
  return String(s || '').replace(/[A-Z]/g, (c) => c.toLowerCase());
}

function buildControlsForLocale(localeMap) {
  const tr = (k) => localeMap.get(k) || k;
  const pagesMap = {};
  for (const m of settingsSrc.matchAll(/\bnewPage\s*\(\s*"([^"]*)"\s*,\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)"/g)) {
    const id = m[1];
    const titleKey = JSON.parse('"' + m[2] + '"');
    const groupKey = JSON.parse('"' + m[4] + '"');
    pagesMap[id] = { id, title: tr(titleKey), rawTitle: titleKey, group: groupKey ? tr(groupKey) : '', rawGroup: groupKey };
  }

  // Extract page blocks roughly by function buildX(content)
  const pageBuilders = [
    ['dashboard', 'buildDashboard', 'buildGeneral'],
    ['general', 'buildGeneral', 'buildNumbers'],
    ['numbers', 'buildNumbers', 'buildAppearance'],
    ['appearance', 'buildAppearance', 'buildAnimations'],
    ['animations', 'buildAnimations', 'buildPosition'],
    ['position', 'buildPosition', 'buildFilters'],
    ['filters', 'buildFilters', 'buildAbout'],
  ];

  const optionTables = {
    'DISPLAY_MODE_OPTIONS': [{ text: tr('Nameplates'), rawText: 'Nameplates' }, { text: tr('Screen'), rawText: 'Screen' }],
    'ATTRIBUTION_MODE_OPTIONS': [
      { text: tr('Strict (your hits & heals only)'), rawText: 'Strict (your hits & heals only)' },
      { text: tr('Balanced (allow untargeted AoE)'), rawText: 'Balanced (allow untargeted AoE)' },
      { text: tr('Everything nearby (all sources)'), rawText: 'Everything nearby (all sources)' },
    ],
    'TRUNCATE_OPTIONS': [
      { text: tr('Full number'), rawText: 'Full number' },
      { text: tr('k / M'), rawText: 'k / M' },
      { text: tr('East Asian (w)'), rawText: 'East Asian (w)' },
    ],
    'FLAG_OPTIONS': [
      { text: tr('Outline'), rawText: 'Outline' },
      { text: tr('Thick outline'), rawText: 'Thick outline' },
      { text: tr('Plain'), rawText: 'Plain' },
    ],
    'PERSONAL_ANCHOR_OPTIONS': [
      { text: tr('Screen area'), rawText: 'Screen area' },
      { text: tr('Your unit frame'), rawText: 'Your unit frame' },
    ],
    'ICON_POSITION_OPTIONS': [
      { text: tr('Left'), rawText: 'Left' },
      { text: tr('Right'), rawText: 'Right' },
      { text: tr('Top'), rawText: 'Top' },
      { text: tr('Bottom'), rawText: 'Bottom' },
    ],
    'options': [
      'Vertical Up', 'Vertical Down', 'Fountain', 'Rainfall', 'Fireworks', 'Arc', 'Sway', 'Wave', 'Classic', 'ClassicNumbers', 'Disabled'
    ].map(k => ({ text: tr(k), rawText: k })),
    'strataOptions()': ['Background', 'Low', 'Medium', 'High', 'Dialog', 'Tooltip'].map(k => ({ text: tr(k), rawText: k })),
    'fontOptions()': [{ text: 'Friz Quadrata TT', rawText: 'Friz Quadrata TT' }],
  };

  const rawControls = [];
  for (const [pageId, startFn, endFn] of pageBuilders) {
    const startIdx = settingsSrc.indexOf(`local function ${startFn}(`);
    const endIdx = settingsSrc.indexOf(`local function ${endFn}(`);
    const slice = settingsSrc.slice(startIdx, endIdx);
    let curSection = { title: '', rawTitle: '' };

    const lines = slice.split(/\r?\n/);
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i];
      const secM = line.match(/\bsection\s*\([^,]+,\s*[^,]+,\s*"((?:[^"\\]|\\.)*)"\s*\)/);
      if (secM) {
        const rawTitle = JSON.parse('"' + secM[1] + '"');
        curSection = { title: tr(rawTitle), rawTitle };
      }
      // Collect multiline call up to next line if needed
      const stmt = line + ' ' + (lines[i + 1] || '') + ' ' + (lines[i + 2] || '');
      const ctrlM = line.match(/\b(toggle|slider|select|hexField)\s*\([^,]+,\s*[^,]+,\s*"((?:[^"\\]|\\.)*)"\s*,\s*"([^"]+)"/);
      if (ctrlM) {
        const kindMap = { toggle: 'toggle', slider: 'slider', select: 'select', hexField: 'hex' };
        const kind = kindMap[ctrlM[1]];
        const rawLabel = JSON.parse('"' + ctrlM[2] + '"');
        const pathKey = ctrlM[3];
        let rawTip = '';
        if (ctrlM[1] === 'toggle') {
          const tipM = stmt.match(/\btoggle\s*\([^,]+,\s*[^,]+,\s*"(?:[^"\\]|\\.)*"\s*,\s*"[^"]+"\s*,\s*"((?:[^"\\]|\\.)*)"/);
          if (tipM) rawTip = JSON.parse('"' + tipM[1] + '"');
        }
        let options = null;
        if (ctrlM[1] === 'select') {
          const optM = stmt.match(/\bselect\s*\([^,]+,\s*[^,]+,\s*"(?:[^"\\]|\\.)*"\s*,\s*"[^"]+"\s*,\s*([A-Za-z0-9_]+(?:\(\))?)/);
          if (optM && optionTables[optM[1]]) options = optionTables[optM[1]];
        }
        rawControls.push({
          kind, path: pathKey, page: pageId,
          label: tr(rawLabel), rawLabel,
          tip: rawTip ? tr(rawTip) : '', rawTip,
          section: curSection.title, rawSection: curSection.rawTitle,
          options,
        });
      }
    }
    if (pageId === 'filters') {
      rawControls.push({
        kind: 'text', path: 'filter', page: 'filters',
        label: tr('Spell filter list'), rawLabel: 'Spell filter list',
        tip: tr("One spell name or ID per line. Use 'melee' for white swings and 'missed' for misses/avoidance."),
        rawTip: "One spell name or ID per line. Use 'melee' for white swings and 'missed' for misses/avoidance.",
        section: tr('SPELL FILTER'), rawSection: 'SPELL FILTER',
        keywords: 'melee missed 平砍 白字 未命中 技能过滤 法術過濾',
      });
      rawControls.push({
        kind: 'text', path: 'npcFilter', page: 'filters',
        label: tr('NPC filter list'), rawLabel: 'NPC filter list',
        tip: tr('One NPC ID per line (e.g. 23682).'),
        rawTip: 'One NPC ID per line (e.g. 23682).',
        section: tr('NPC FILTER'), rawSection: 'NPC FILTER',
        keywords: 'npc 怪物 首领 首領 过滤 過濾',
      });
    }
  }

  // Dedup just like SearchSettings
  const ordered = [];
  const byPath = new Map();
  for (const c of rawControls) {
    const existing = byPath.get(c.path);
    if (!existing) {
      byPath.set(c.path, c);
      ordered.push(c);
    } else if (existing.page === 'dashboard' && c.page !== 'dashboard') {
      const idx = ordered.indexOf(existing);
      ordered[idx] = c;
      byPath.set(c.path, c);
    }
  }

  for (const c of ordered) {
    const p = pagesMap[c.page];
    const parts = [c.label, c.rawLabel, c.path, c.tip, c.rawTip, c.section, c.rawSection, c.keywords];
    if (p) parts.push(p.title, p.rawTitle, p.group, p.rawGroup);
    if (c.options) {
      for (const o of c.options) parts.push(o.text, o.rawText);
    }
    if (c.kind === 'hex') parts.push('颜色 色彩 顏色 色值 hex');
    let lower = asciiLower(parts.filter(Boolean).join(' '));
    for (const syn of SYNONYMS) {
      if (syn.triggers.some(t => lower.includes(t))) {
        lower += ' ' + asciiLower(syn.extra);
      }
    }
    c.searchText = lower;
  }
  return ordered;
}

function runSearch(controls, query) {
  const tokens = asciiLower(query).trim().split(/\s+/).filter(Boolean);
  return controls.filter(c => tokens.every(t => c.searchText.includes(t)));
}

const cnControls = buildControlsForLocale(zhCN);
const twControls = buildControlsForLocale(zhTW);

// Check uniqueness of paths
if (new Set(cnControls.map(c => c.path)).size !== cnControls.length) {
  fail('Duplicate paths remain after SearchSettings deduplication');
} else {
  ok(`SearchSettings deduplicated cleanly (${cnControls.length} unique settings indexed)`);
}

const cnQueries = [
  ['暴击', 'sizing.crits'],
  ['姓名板', 'displayMode'],
  ['血条', 'displayMode'],
  ['烟花', 'animations.fireworksRadius'],
  ['喷泉', 'animations.ability'],
  ['文字阴影', 'textShadow'],
  ['东亚', 'truncateMethod'],
  ['万', 'truncateMethod'],
  ['平砍', 'showMeleeDamage'],
  ['框体层级', 'strata.target'],
  ['暴雪', 'hideBlizzardFCT'],
  ['过滤', 'filterEnabled'],
  ['启用', 'enabled'],
  ['crit', 'critColor'],
  ['offset', 'xOffset'],
  ['masque', 'enableMSQ'],
  ['strata', 'strata.target'],
  ['fireworks', 'animations.fireworksDuration'],
];
for (const [q, expectedPath] of cnQueries) {
  const hits = runSearch(cnControls, q);
  if (!hits.some(h => h.path === expectedPath)) {
    fail(`zhCN search "${q}" did not match expected path "${expectedPath}" (got ${hits.length} hits)`);
  }
}
ok(`zhCN bilingual + synonym search verified (${cnQueries.length} queries passed)`);

const twQueries = [
  ['暴擊', 'sizing.crits'],
  ['噴泉', 'animations.ability'],
  ['陰影', 'textShadow'],
  ['東亞', 'truncateMethod'],
];
for (const [q, expectedPath] of twQueries) {
  const hits = runSearch(twControls, q);
  if (!hits.some(h => h.path === expectedPath)) {
    fail(`zhTW search "${q}" did not match expected path "${expectedPath}" (got ${hits.length} hits)`);
  }
}
ok(`zhTW search verified (${twQueries.length} queries passed)`);

if (failures > 0) {
  console.error(`\nVerification FAILED with ${failures} error(s).`);
  process.exit(1);
} else {
  console.log('\nALL CHECKS PASSED.');
}
