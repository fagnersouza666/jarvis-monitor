import {
  accessSync, constants, copyFileSync, lstatSync, mkdirSync, mkdtempSync,
  readFileSync, renameSync, rmdirSync, rmSync, writeFileSync,
} from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const project = new URL('../', import.meta.url);
const versionPattern = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/;
const levels = ['major', 'minor', 'patch'];

const jsonFiles = [
  ['package.json', document => [document]],
  ['package-lock.json', document => [document, document.packages?.['']]],
  ['src-tauri/tauri.conf.json', document => [document]],
];
const cargoFiles = [
  ['telemetry/Cargo.toml', '[package]', ['jarvis-telemetry']],
  ['telemetry/Cargo.lock', '[[package]]', ['jarvis-telemetry']],
  ['src-tauri/Cargo.toml', '[package]', ['jarvis-monitor']],
  ['src-tauri/Cargo.lock', '[[package]]', ['jarvis-monitor', 'jarvis-telemetry']],
];

function filePath(path) {
  return fileURLToPath(new URL(path, project));
}

function requireVersion(path, actual, expected) {
  if (actual !== expected) {
    throw new Error(`${path}: esperava ${expected}, encontrei ${actual ?? 'versão ausente'}.`);
  }
}

function readVersions(current, next) {
  const files = new Map();
  for (const [path, versionObjects] of jsonFiles) {
    const document = JSON.parse(readFileSync(filePath(path), 'utf8'));
    for (const entry of versionObjects(document)) {
      requireVersion(path, entry?.version, current);
      entry.version = next;
    }
    files.set(path, `${JSON.stringify(document, null, 2)}\n`);
  }

  for (const [path, header, packageNames] of cargoFiles) {
    let contents = readFileSync(filePath(path), 'utf8');
    const escapedHeader = header.replaceAll('[', '\\[').replaceAll(']', '\\]');
    for (const name of packageNames) {
      const entry = new RegExp(`^(${escapedHeader}\\r?\\nname = "${name}"\\r?\\nversion = ")([^"\\r\\n]+)(")`, 'gm');
      const matches = [...contents.matchAll(entry)];
      if (matches.length !== 1) {
        throw new Error(`${path}: esperava uma entrada de ${name}.`);
      }
      requireVersion(`${path} (${name})`, matches[0][2], current);
      contents = contents.replace(entry, (_match, prefix, _version, suffix) => `${prefix}${next}${suffix}`);
    }
    files.set(path, contents);
  }
  return files;
}

function currentVersion() {
  const version = readFileSync(filePath('VERSION'), 'utf8').replace(/\n+$/, '');
  if (version.match(versionPattern)?.[0] !== version) {
    throw new Error('VERSION deve conter uma versão no formato N.N.N.');
  }
  return version;
}

function checkVersion() {
  const version = currentVersion();
  readVersions(version, version);
  console.log(`Versão ${version} sincronizada.`);
}

function writeVersions(files) {
  const staged = [];
  const replaced = [];
  const retained = new Set();
  try {
    for (const [path, contents] of files) {
      const target = filePath(path);
      if (!lstatSync(target).isFile()) throw new Error(`${path} deve ser um arquivo regular.`);
      accessSync(target, constants.W_OK);
      const temporary = mkdtempSync(join(dirname(target), '.jarvis-version-'));
      const entry = { target, temporary, previous: join(temporary, 'original'), next: join(temporary, 'novo') };
      staged.push(entry);
      copyFileSync(target, entry.previous);
      copyFileSync(target, entry.next);
      writeFileSync(entry.next, contents);
    }
    for (const entry of staged) {
      renameSync(entry.next, entry.target);
      replaced.push(entry);
    }
  } catch (error) {
    const backups = [];
    for (const entry of replaced.reverse()) {
      try {
        renameSync(entry.previous, entry.target);
      } catch {
        retained.add(entry.temporary);
        backups.push(`${entry.target} em ${entry.previous}`);
      }
    }
    if (backups.length) {
      throw new Error(`${error.message}\nRestaure os backups preservados:\n${backups.join('\n')}`, { cause: error });
    }
    throw error;
  } finally {
    for (const { temporary } of staged) {
      if (!retained.has(temporary)) rmSync(temporary, { recursive: true, force: true });
    }
  }
}

function bumpVersion(level) {
  // O bloqueio serializa incrementos no mesmo diretório de trabalho.
  const lock = filePath('build-support/version.lock');
  mkdirSync(dirname(lock), { recursive: true });
  try {
    mkdirSync(lock);
  } catch (error) {
    if (error.code === 'EEXIST') throw new Error('Já existe um incremento de versão em andamento.');
    throw error;
  }

  try {
    const current = currentVersion();
    const position = levels.indexOf(level);
    const next = current.split('.').map((part, index) => {
      if (index < position) return part;
      if (index > position) return '0';
      return String(BigInt(part) + 1n);
    }).join('.');

    // Valide a versão de todos os arquivos antes de escrever o primeiro.
    const files = readVersions(current, next);
    files.set('VERSION', `${next}\n`);
    writeVersions(files);
    console.log(`Versão atualizada de ${current} para ${next}.`);
  } finally {
    rmdirSync(lock);
  }
}

try {
  const args = process.argv.slice(2);
  if (args.length === 1 && args[0] === 'check') checkVersion();
  else if (args.length === 2 && args[0] === 'bump' && levels.includes(args[1])) bumpVersion(args[1]);
  else throw new Error('Use npm run version:check ou npm run version:bump -- patch|minor|major.');
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
