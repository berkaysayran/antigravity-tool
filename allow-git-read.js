// One-time setup: lets background Antigravity jobs list, search and read the history of a Git project.
// Run: node allow-git-read.js   (keeps your other settings and makes a backup first)
'use strict';
const fs = require('fs');
const os = require('os');
const path = require('path');

const dir = path.join(os.homedir(), '.gemini', 'antigravity-cli');
const file = path.join(dir, 'settings.json');
// Antigravity matches the whole command, so these are patterns. Characters that could chain a second command are excluded.
const ALLOW = ['command(regex:git (ls-files|grep|log|diff)( [^;&|<>$`(){}@\\r\\n]*)?)',
  // Tests: exactly this form, no --allow-* flags, so Deno's own sandbox stays on (no file, network or env access).
  'command(regex:deno test --no-lock --node-modules-dir=none( --preload=scripts/future-clock\\.ts)? supabase/functions[A-Za-z0-9_./-]*)',
  'mcp(hindsight/recall)']; // search memories only
const DENY = ['command(regex:git (grep|log) .*(--no-index|--output|--open-files-in-pager|-O).*)',
  // diff/log can run external programs (--ext-diff, --textconv) or read/write arbitrary files (--no-index, --output).
  'command(regex:git (diff|log) .*(--no-index|--output|--ext-diff|--textconv|-O).*)'];
// Rules written by the first version of this script.
const OLD = ['command(git ls-files)', 'command(git grep)', 'command(git log)',
  'command(regex:git (grep|log) .*(--no-index|--output|-O).*)'];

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
console.log('Done. Allowed: git ls-files, git grep, git log (with options), git diff, sandboxed deno test, and Hindsight search.');
