#!/usr/bin/env node
'use strict';
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const packaged = path.join(__dirname, '..', 'native', 'Desktop Drawer.app');
const args = process.argv.slice(2);
const command = args.shift() || 'help';
const run = (file, args) => execFileSync(file, args, { stdio: 'pipe' });
try {
  if (command === 'help' || command === '--help') {
    console.log('desktop-drawer install [--app-dir PATH]\ndesktop-drawer open\ndesktop-drawer --version');
  } else if (command === '--version') {
    console.log(require('../package.json').version);
  } else {
    if (process.platform !== 'darwin' || process.arch !== 'arm64') {
      throw new Error('This build requires an Apple Silicon Mac.');
    }
    const defaultDir = path.join(os.homedir(), 'Applications');
    if (command === 'install') {
      let directory = defaultDir;
      if (args.length) {
        if (args.length !== 2 || args[0] !== '--app-dir' || !path.isAbsolute(args[1])) {
          throw new Error('Usage: desktop-drawer install [--app-dir ABSOLUTE_PATH]');
        }
        directory = args[1];
      }
      run('/usr/bin/codesign', ['--verify', '--deep', '--strict', packaged]);
      fs.mkdirSync(directory, { recursive: true });
      const target = path.join(directory, 'Desktop Drawer.app');
      if (fs.existsSync(target)) {
        const identifier = run('/usr/libexec/PlistBuddy', ['-c', 'Print :CFBundleIdentifier', path.join(target, 'Contents', 'Info.plist')]).toString().trim();
        if (identifier !== 'dev.local.desktopdrawer') throw new Error('Target belongs to another application.');
      }
      const stage = fs.mkdtempSync(path.join(directory, '.desktop-drawer-'));
      let backup;
      try {
        const copy = path.join(stage, 'Desktop Drawer.app');
        run('/usr/bin/ditto', [packaged, copy]);
        run('/usr/bin/codesign', ['--verify', '--deep', '--strict', copy]);
        if (fs.existsSync(target)) {
          backup = path.join(stage, 'Previous.app');
          fs.renameSync(target, backup);
        }
        try { fs.renameSync(copy, target); }
        catch (error) {
          if (backup) fs.renameSync(backup, target);
          throw error;
        }
        console.log('Installed ' + target);
        if (backup) console.log('Previous version retained at ' + backup);
      } finally {
        if (!backup) fs.rmSync(stage, { recursive: true, force: true });
      }
    } else if (command === 'open' && args.length === 0) {
      const installed = path.join(defaultDir, 'Desktop Drawer.app');
      run('/usr/bin/open', [fs.existsSync(installed) ? installed : packaged]);
    } else {
      throw new Error('Unknown command. Run desktop-drawer --help.');
    }
  }
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
