import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';

const version = readFileSync('VERSION', 'utf8').replace(/\n+$/, '');
if (!/^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$/.test(version)) {
  throw new Error('Versão inválida em VERSION. Use o formato X.Y.Z.');
}

const html = readFileSync('ui/index.html', 'utf8');
const versionMarker = '{{JARVIS_VERSION}}';
if (!html.includes(versionMarker)) {
  throw new Error('Marcador da versão ausente em ui/index.html.');
}
mkdirSync('web-dist', { recursive: true });
writeFileSync('web-dist/index.html', html.replace(versionMarker, version));
copyFileSync('ui/style.css', 'web-dist/style.css');
