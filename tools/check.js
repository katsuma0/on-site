#!/usr/bin/env node
/* Zero-dependency CI check for on-camp (no browser, no npm install).
 *
 *   1. Every JS file passes `node --check` (syntax).
 *   2. The parks data parses (data/parks.js -> window.PARKS) and is non-trivial.
 *   3. The share module (share.js) loads, exposes its API, and its
 *      encode/decode round-trips unicode safely into a #/shared/ deep link.
 *   4. Every local file referenced by index.html exists, and share.js loads
 *      before app.js.
 *   5. Every local file precached by the service worker (CORE) exists, the
 *      cache version is declared, and share.js and the design system
 *      (assets/ios.css + assets/icons.svg) are precached.
 *   6. House style: no em dashes, typographic apostrophes in French, the
 *      app version and the service worker cache in lockstep.
 *   7. The iOS project: MARKETING_VERSION matches the app version, every
 *      item the Bundle Web App phase copies exists, every file the project
 *      references exists, and the English permission prompts in
 *      InfoPlist.strings match the project's INFOPLIST_KEY_* values.
 *
 * Exit code is non-zero if anything fails.
 */
'use strict';
var cp = require('child_process');
var fs = require('fs');
var path = require('path');

var ROOT = path.join(__dirname, '..');
var fails = [], passes = 0;
function ok(n) { passes++; console.log('  ✓ ' + n); }
function bad(n, d) { fails.push(n + (d ? ', ' + d : '')); console.log('  ✗ ' + n + (d ? ', ' + d : '')); }
function rel(p) { return path.join(ROOT, p); }

// ---- 1. syntax ----
console.log('\n[1] Syntax (node --check)');
['app.js', 'share.js', 'service-worker.js',
 'data/parks.js', 'data/ecosystem.js', 'tools/check.js'].forEach(function (f) {
  if (!fs.existsSync(rel(f))) { bad(f, 'missing'); return; }
  try { cp.execFileSync(process.execPath, ['--check', rel(f)], { stdio: 'pipe' }); ok(f); }
  catch (e) { bad(f, 'syntax error'); }
});

// ---- 2. parks data ----
console.log('\n[2] Parks data');
try {
  global.window = global.window || {};
  require(rel('data/parks.js'));
  var P = global.window.PARKS_DATA;
  if (Array.isArray(P) && P.length > 20) ok('parks parse (' + P.length + ')'); else bad('parks count', 'got ' + (P && P.length));
  var badP = (P || []).filter(function (x) { return !x.id || !x.name; });
  if (badP.length) bad('parks missing id/name', String(badP.length)); else ok('all parks have id + name');
} catch (e) { bad('parks data load', e.message); }

// ---- 3. share module ----
console.log('\n[3] Share module');
try {
  global.window = global.window || {};
  require(rel('share.js'));
  var OS = global.window.OnShare;
  if (!OS) bad('OnShare defined', 'window.OnShare missing');
  else {
    var need = ['config', 'encode', 'decode', 'link', 'makeCard', 'share'];
    var miss = need.filter(function (m) { return typeof OS[m] !== 'function'; });
    if (miss.length) bad('OnShare API', 'missing ' + miss.join(', ')); else ok('OnShare exposes ' + need.join('/'));
    var round = OS.decode(OS.encode({ t: 'camp-review', title: 'Aaron', x: 'ábc/+=' }));
    if (round && round.title === 'Aaron' && round.x === 'ábc/+=') ok('encode/decode round-trips (unicode-safe)'); else bad('encode/decode', JSON.stringify(round));
    OS.config({ app: 'on-camp', base: 'https://katsuma.ca/on-site/' });
    if (/on-site\/#\/shared\//.test(OS.link({ t: 'camp-review' }))) ok('link builds a #/shared/ deep link'); else bad('link format', OS.link({ t: 'camp-review' }));
  }
} catch (e) { bad('share module load', e.message); }

// ---- 4. index.html references ----
console.log('\n[4] index.html references');
try {
  var idx = fs.readFileSync(rel('index.html'), 'utf8');
  var refs = [];
  (idx.match(/(?:src|href)="([^"]+)"/g) || []).forEach(function (m) {
    var u = m.replace(/^(?:src|href)="/, '').replace(/"$/, '');
    if (/^(https?:|data:|mailto:|#|\/\/)/.test(u)) return;
    refs.push(u.split('#')[0].split('?')[0]);
  });
  var idxMissing = refs.filter(function (u) { return u && !fs.existsSync(rel(u)); });
  if (idxMissing.length) bad('index.html references a missing file', idxMissing.join(', ')); else ok('all ' + refs.length + ' local references exist');
  if (/share\.js/.test(idx) && idx.indexOf('share.js') < idx.indexOf('app.js')) ok('share.js loads before app.js'); else bad('share.js order', 'missing or after app.js');
  if (/id="view-shared"/.test(idx)) ok('receive view (#view-shared) present'); else bad('receive view', 'view-shared missing');
} catch (e) { bad('index.html', e.message); }

// ---- 5. service worker ----
console.log('\n[5] Service worker');
try {
  var sw = fs.readFileSync(rel('service-worker.js'), 'utf8');
  var cm = sw.match(/const CACHE = '([^']+)'/);
  if (cm) ok('cache version declared (' + cm[1] + ')'); else bad('cache version', 'no CACHE constant');
  var core = (sw.match(/const CORE = \[([\s\S]*?)\];/) || [])[1] || '';
  var locals = (core.match(/'\.\/[^']*'/g) || []).map(function (s) { return s.replace(/'/g, '').replace(/^\.\//, ''); }).filter(Boolean);
  var swMissing = locals.filter(function (p) { return p && !fs.existsSync(rel(p)); });
  if (swMissing.length) bad('precached file missing', swMissing.join(', ')); else ok('all ' + locals.length + ' precached files exist');
  if (/'\.\/share\.js'/.test(sw)) ok('share.js is precached'); else bad('share.js precache', 'not in CORE');
  if (/'\.\/assets\/ios\.css'/.test(sw) && /'\.\/assets\/icons\.svg'/.test(sw)) ok('design system (ios.css + icons.svg) is precached'); else bad('design system precache', 'assets/ios.css or assets/icons.svg not in CORE');
  if (!/styles\.css/.test(sw)) ok('retired styles.css is not precached'); else bad('styles.css precache', 'still referenced by CORE');
} catch (e) { bad('service worker', e.message); }

// ---- 6. house style ----
console.log('\n[6] House style');
try {
  var STYLED = ['app.js', 'index.html', 'assets/ios.css', 'share.js', 'service-worker.js'];
  var dashed = STYLED.filter(function (f) { return fs.existsSync(rel(f)) && fs.readFileSync(rel(f), 'utf8').indexOf('\u2014') >= 0; });
  if (dashed.length) bad('em dash present', dashed.join(', ')); else ok('no em dashes in ' + STYLED.length + ' files');
  var appSrc = fs.readFileSync(rel('app.js'), 'utf8');
  var frm = appSrc.match(/(?:const|var|let)\s+FR\s*=\s*\{([\s\S]*?)\n\};/);
  if (!frm) bad('FR dictionary', 'block not found');
  else {
    var esc = (frm[1].match(/\\'/g) || []).length;
    if (esc) bad('FR dictionary straight apostrophes', esc + ' escaped \\\' (use the typographic apostrophe)'); else ok('FR dictionary uses the typographic apostrophe');
  }
  // the service worker cache number is the app version as major * 1000 + minor, plus two
  // (0.239 <-> scout-v241, 1.0 <-> scout-v1002), so every release gets a cache of its own
  var vm = appSrc.match(/var APP_VERSION='(\d+)\.(\d+)'/), cmv = fs.readFileSync(rel('service-worker.js'), 'utf8').match(/const CACHE = 'scout-v(\d+)'/);
  var vnum = vm ? parseInt(vm[1], 10) * 1000 + parseInt(vm[2], 10) : null, vstr = vm ? vm[1] + '.' + vm[2] : '?';
  if (vm && cmv && vnum + 2 === parseInt(cmv[1], 10)) ok('version lockstep (' + vstr + ' <-> scout-v' + cmv[1] + ')');
  else bad('version lockstep', 'APP_VERSION ' + vstr + ' vs CACHE scout-v' + (cmv && cmv[1]) + ' (want scout-v' + (vnum + 2) + ')');
  // a changelog line is written only for feature releases, so the newest one may trail the app version but never lead it
  var idxSrc = fs.readFileSync(rel('index.html'), 'utf8'), firstVer = idxSrc.match(/class="vv">v(\d+)\.(\d+)</);
  var fnum = firstVer ? parseInt(firstVer[1], 10) * 1000 + parseInt(firstVer[2], 10) : null;
  if (vm && firstVer && fnum <= vnum) ok('newest changelog line (v' + firstVer[1] + '.' + firstVer[2] + ') is not ahead of APP_VERSION ' + vstr);
  else bad('changelog line', 'first verline is v' + (firstVer && firstVer[1] + '.' + firstVer[2]) + ', APP_VERSION is ' + vstr);
} catch (e) { bad('house style', e.message); }

// ---- 7. iOS project ----
console.log('\n[7] iOS project');
try {
  var pbx = fs.readFileSync(rel('ios/ONsite.xcodeproj/project.pbxproj'), 'utf8');
  var appV = (fs.readFileSync(rel('app.js'), 'utf8').match(/var APP_VERSION='([^']+)'/) || [])[1];
  var mvs = (pbx.match(/MARKETING_VERSION = [^;]+;/g) || []).map(function (m) { return m.replace(/MARKETING_VERSION = |;/g, ''); });
  if (mvs.length && mvs.every(function (v) { return v === appV; })) ok('MARKETING_VERSION ' + mvs.join(', ') + ' matches APP_VERSION ' + appV);
  else bad('MARKETING_VERSION', mvs.join(', ') + ' vs APP_VERSION ' + appV);
  /* the App Store rejects an app whose widget carries another build number */
  var builds = (pbx.match(/CURRENT_PROJECT_VERSION = [^;]+;/g) || []).map(function (b) { return b.replace(/CURRENT_PROJECT_VERSION = |;/g, ''); });
  if (builds.length && builds.every(function (b) { return b === builds[0]; })) ok('the app and its widget share build ' + builds[0]);
  else bad('CURRENT_PROJECT_VERSION differs between targets', builds.join(', '));
  var loop = pbx.match(/for item in ([^;]+?); do/);
  if (!loop) bad('Bundle Web App', 'copy list not found');
  else {
    var items = loop[1].trim().split(/\s+/), missing = items.filter(function (it) { return !fs.existsSync(rel(it)); });
    if (missing.length) bad('Bundle Web App copies missing files', missing.join(', ')); else ok('Bundle Web App copies ' + items.length + ' items, all present');
  }
  var refs = [], re = /isa = PBXFileReference;[^}]*?path = ("?)([^";]+)\1; sourceTree = "<group>"/g, m;
  while ((m = re.exec(pbx))) refs.push(m[2]);
  var gone = refs.filter(function (r) { return !fs.existsSync(rel('ios/App/' + r)) && !fs.existsSync(rel('ios/Widget/' + r)); });
  if (gone.length) bad('project references missing files', gone.join(', ')); else ok('all ' + refs.length + ' files the project references exist');
  var strings = fs.readFileSync(rel('ios/App/en.lproj/InfoPlist.strings'), 'utf8'), drift = [];
  ['NSCameraUsageDescription', 'NSPhotoLibraryUsageDescription', 'NSPhotoLibraryAddUsageDescription', 'NSLocationWhenInUseUsageDescription'].forEach(function (k) {
    var inProj = (pbx.match(new RegExp('INFOPLIST_KEY_' + k + ' = "([^"]+)";')) || [])[1];
    var inStr = (strings.match(new RegExp('"' + k + '" = "([^"]+)";')) || [])[1];
    if (!inProj || inProj !== inStr) drift.push(k);
  });
  if (drift.length) bad('permission prompts differ between project and en InfoPlist.strings', drift.join(', ')); else ok('English permission prompts match the project');
} catch (e) { bad('iOS project', e.message); }

console.log('\n' + (fails.length ? ('FAILED: ' + fails.length + ' check(s)\n - ' + fails.join('\n - ')) : ('ALL ' + passes + ' CHECKS PASSED')));
process.exit(fails.length ? 1 : 0);
