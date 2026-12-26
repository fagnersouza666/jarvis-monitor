import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { copyFileSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import test from 'node:test';

const baseline = '1.2.3';
const dependency = { version: baseline, integrity: 'valor-sintetico' };

function packageEntry(header, name, version) {
  return `${header}\nname = "${name}"\nversion = "${version}"\n`;
}

function projectFiles(version, desktopLockVersion = version) {
  const json = value => `${JSON.stringify(value, null, 2)}\n`;
  const telemetry = packageEntry('[[package]]', 'jarvis-telemetry', version);
  const desktop = packageEntry('[[package]]', 'jarvis-monitor', desktopLockVersion);
  const external = packageEntry('[[package]]', 'libc', baseline);
  return {
    VERSION: `${version}\n`,
    'package.json': json({ name: 'jarvis-monitor-desktop', version }),
    'package-lock.json': json({ version, packages: { '': { version }, 'node_modules/external': dependency } }),
    'src-tauri/tauri.conf.json': json({ version, bundle: { active: true } }),
    'telemetry/Cargo.toml': packageEntry('[package]', 'jarvis-telemetry', version),
    'src-tauri/Cargo.toml': packageEntry('[package]', 'jarvis-monitor', version),
    'telemetry/Cargo.lock': `version = 4\n\n${telemetry}\n${external}`,
    'src-tauri/Cargo.lock': `version = 4\n\n${desktop}\n${telemetry}\n${external}`,
  };
}

function fixture(t, files) {
  const directory = mkdtempSync(join(tmpdir(), 'jarvis-version-'));
  t.after(() => rmSync(directory, { recursive: true, force: true }));
  const script = join(directory, 'scripts/version.mjs');
  mkdirSync(dirname(script));
  copyFileSync(new URL('./version.mjs', import.meta.url), script);
  for (const [path, contents] of Object.entries(files)) {
    const target = join(directory, path);
    mkdirSync(dirname(target), { recursive: true });
    writeFileSync(target, contents);
  }

  return {
    run: (...args) => spawnSync(process.execPath, [script, ...args], { encoding: 'utf8' }),
    bumpWithRenameFailure: () => {
      const preload = join(directory, 'simula-falha.cjs');
      writeFileSync(preload, `
        const fs = require('node:fs');
        const { basename } = require('node:path');
        const rename = fs.renameSync;
        fs.renameSync = (from, to) => {
          if (basename(to) === 'VERSION') throw new Error('Falha de escrita simulada');
          return rename(from, to);
        };
        require('node:module').syncBuiltinESMExports();
      `);
      return spawnSync(process.execPath, ['--require', preload, script, 'bump', 'patch'], { encoding: 'utf8' });
    },
    assertNoStaging: () => {
      const entries = readdirSync(directory, { recursive: true });
      assert.ok(entries.every(entry => !entry.includes('.jarvis-version-') && !entry.includes('version.lock')));
    },
    assertFiles: expected => {
      for (const [path, contents] of Object.entries(expected)) {
        assert.equal(readFileSync(join(directory, path), 'utf8'), contents, path);
      }
    },
  };
}

for (const [level, version] of [['patch', '1.2.4'], ['minor', '1.3.0'], ['major', '2.0.0']]) {
  test(`${level} incrementa e sincroniza as versões do projeto`, t => {
    const project = fixture(t, projectFiles(baseline));
    const bump = project.run('bump', level);
    assert.equal(bump.status, 0, bump.stderr);
    project.assertFiles(projectFiles(version));
    const check = project.run('check');
    assert.equal(check.status, 0, check.stderr);
  });
}

test('inconsistência no último lockfile impede alteração dos arquivos', t => {
  const files = projectFiles(baseline, '2.0.1');
  const project = fixture(t, files);
  const check = project.run('check');
  assert.equal(check.status, 1);
  assert.match(check.stderr, /src-tauri\/Cargo\.lock/);
  assert.equal(project.run('bump', 'patch').status, 1);
  project.assertFiles(files);
});

test('falha na última gravação restaura os arquivos atualizados', t => {
  const files = projectFiles(baseline);
  const project = fixture(t, files);
  const result = project.bumpWithRenameFailure();
  assert.equal(result.status, 1);
  assert.match(result.stderr, /Falha de escrita simulada/);
  project.assertFiles(files);
  project.assertNoStaging();
  const retry = project.run('bump', 'patch');
  assert.equal(retry.status, 0, retry.stderr);
  project.assertFiles(projectFiles('1.2.4'));
});

test('tipo de incremento desconhecido é recusado', t => {
  const files = projectFiles(baseline);
  const project = fixture(t, files);
  assert.equal(project.run('bump', 'qualquer').status, 1);
  project.assertFiles(files);
});

test('espaços em VERSION são recusados antes do build', t => {
  const files = { ...projectFiles(baseline), VERSION: `${baseline} \n` };
  const project = fixture(t, files);
  const check = project.run('check');
  assert.equal(check.status, 1);
  assert.match(check.stderr, /VERSION deve conter/);
  project.assertFiles(files);
});
