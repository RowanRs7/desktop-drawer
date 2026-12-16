const { test } = require('node:test');
const assert = require('node:assert/strict');
const { execFileSync, spawnSync } = require('node:child_process');
const path = require('node:path');
const fs = require('node:fs');
const os = require('node:os');
const cli = path.join(__dirname, '../bin/desktop-drawer.cjs');
test('CLI reports version and rejects invalid commands', () => {
  assert.equal(execFileSync(process.execPath, [cli, '--version'], { encoding: 'utf8' }).trim(), '0.2.1');
  assert.equal(spawnSync(process.execPath, [cli, 'unknown']).status, 1);
});
test('Packaged app installs with valid signature; unrelated target is preserved', () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'desktop-drawer-npm-'));
  try {
    execFileSync(process.execPath, [cli, 'install', '--app-dir', root]);
    const target = path.join(root, 'Desktop Drawer.app');
    execFileSync('/usr/bin/codesign', ['--verify', '--deep', '--strict', target]);
    const plist = path.join(target, 'Contents/Info.plist');
    execFileSync('/usr/libexec/PlistBuddy', ['-c', 'Set :CFBundleIdentifier test.other.app', plist]);
    assert.equal(spawnSync(process.execPath, [cli, 'install', '--app-dir', root]).status, 1);
    assert.match(execFileSync('/usr/libexec/PlistBuddy', ['-c', 'Print :CFBundleIdentifier', plist]).toString(), /test.other.app/);
  } finally { fs.rmSync(root, { recursive: true, force: true }); }
});
