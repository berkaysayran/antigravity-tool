// One-time setup: lets background Antigravity jobs list, search and read the history of a Git project.
// Run: node allow-git-read.js   (keeps your other settings and makes a backup first)
'use strict';
const fs = require('fs');
const os = require('os');
const path = require('path');

const dir = path.join(os.homedir(), '.gemini', 'antigravity-cli');
const file = path.join(dir, 'settings.json');
// Antigravity matches the whole command, so these are patterns. Git accepts shortened options (--open for
// --open-files-in-pager), so this lists what IS allowed, spelled in full, instead of what is not. Anything else that
// starts with "-" does not match. Arguments are plain ASCII: shells read other quote characters as quotes.
const BARE = '[A-Za-z0-9_./:!+=][A-Za-z0-9_./:!+=^~*?\\[\\]\\\\%#-]*';
const QUOTED = ['"', "'"].map((q) => `${q}[A-Za-z0-9_./:!+=^~*?\\[\\]\\\\%#, ][A-Za-z0-9_./:!+=^~*?\\[\\]\\\\%#, -]*${q}`);
const VALUE = `(?:[A-Za-z0-9_./:!+=^~%#-]+|"[A-Za-z0-9_./:!+=^~%#, -]*"|'[A-Za-z0-9_./:!+=^~%#, -]*')`;
const OPTIONS = [
  '--', '-[0-9]+', '-[ABCUn][0-9]*', '-[nilLcwFEIhpoems]+', `-[SG]${VALUE}`,
  '--(?:others|cached|staged|modified|exclude-standard|stage|line-number|ignore-case|files-with-matches|files-without-match)',
  '--(?:count|word-regexp|fixed-strings|extended-regexp|untracked|heading|break|only-matching|show-function)',
  '--(?:oneline|stat|numstat|shortstat|name-only|name-status|patch|graph|all|follow|reverse|decorate|no-merges|merges|no-color)',
  `--(?:max-count|since|until|after|before|author|grep|format|pretty|date|unified)=${VALUE}`,
];
const ARG = `(?:${[...OPTIONS, BARE, ...QUOTED].join('|')})`;
const ALLOW = [`command(regex:git (ls-files|grep|log|diff)( +${ARG})*)`,
  'mcp(hindsight/recall)']; // search memories only, if a Hindsight server is set up
// Your test commands (AGY_TEST_COMMAND, several separated by ";"): as written, plus an optional narrower path, no other arguments.
for (const c of (process.env.AGY_TEST_COMMAND || '').split(';').map((x) => x.trim()).filter(Boolean)) {
  ALLOW.push(`command(regex:${c.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}[A-Za-z0-9_./-]*)`);
}
const DENY = ['command(regex:git (grep|log) .*(--no-index|--output|--open-files-in-pager|-O).*)',
  // diff/log can run external programs (--ext-diff, --textconv) or read/write arbitrary files (--no-index, --output).
  'command(regex:git (diff|log) .*(--no-index|--output|--ext-diff|--textconv|-O).*)',
  // Nothing may be written into a .git folder (GIT~1 is its short name on Windows): Git runs programs named there.
  'write_file(regex:.*[\\\\/](\\.[Gg][Ii][Tt]|[Gg][Ii][Tt]~[0-9])([\\\\/.: ].*)?)'];
// Rules written by earlier versions of this script, removed on the next run.
const OLD = ['command(git ls-files)', 'command(git grep)', 'command(git log)',
  'command(regex:git (grep|log) .*(--no-index|--output|-O).*)',
  'command(regex:git (ls-files|grep|log)( [^;&|<>$`(){}@\\r\\n]*)?)',
  'command(regex:git (ls-files|grep|log|diff)( [^;&|<>$`(){}@\\r\\n]*)?)'];

let settings = {};
if (fs.existsSync(file)) {
  const text = fs.readFileSync(file, 'utf8').replace(/^﻿/, '');
  try { settings = text.trim() ? JSON.parse(text) : {}; } catch (_) {
    console.error('Could not read settings.json, so nothing was changed.');
    process.exit(1);
  }
  const backup = file + '.backup';
  if (!fs.existsSync(backup)) fs.copyFileSync(file, backup);
}
settings.permissions = settings.permissions || {};
const merge = (key, rules) => {
  const kept = (settings.permissions[key] || []).filter((r) => !OLD.includes(r));
  settings.permissions[key] = [...new Set([...kept, ...rules])];
};
merge('allow', ALLOW);
merge('deny', DENY);
fs.mkdirSync(dir, { recursive: true });
fs.writeFileSync(file, JSON.stringify(settings, null, 2) + '\n');
console.log('Done. Allowed: git ls-files, git grep, git log (with options), git diff, memory search, and any AGY_TEST_COMMAND.');
