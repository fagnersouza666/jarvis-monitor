#!/usr/bin/env bash
# Instala o aplicativo para o usuário atual sem privilégios de administrador.
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
version_pattern='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
expected_version=''
if [[ -n "${1:-}" ]]; then
  deb_file="$1"
else
  expected_version="$(<"$project_dir/VERSION")"
  if [[ ! "$expected_version" =~ $version_pattern ]]; then
    printf 'Versão inválida em VERSION. Use o formato X.Y.Z.\n' >&2
    exit 1
  fi
  deb_file="$project_dir/release/jarvis-monitor_${expected_version}_amd64.deb"
fi
[[ -f "$deb_file" ]] || { printf 'Pacote não encontrado: %s\n' "$deb_file" >&2; exit 1; }
version="$(dpkg-deb --field -- "$deb_file" Version)"
if [[ "$(dpkg-deb --field -- "$deb_file" Package)" != 'jarvis-monitor' ||
      ! "$version" =~ $version_pattern ]]; then
  printf 'O arquivo precisa ser um pacote jarvis-monitor com versão no formato X.Y.Z.\n' >&2
  exit 1
fi
if [[ "$version" != "${expected_version:-$version}" ]]; then
  printf 'A versão do pacote difere de VERSION (%s).\n' "$expected_version" >&2
  exit 1
fi
app_dir="$HOME/.local/lib/jarvis-monitor/$version"
entry_file="$HOME/.local/share/applications/local.jarvis.Monitor.desktop"
icon_file="$HOME/.local/share/icons/hicolor/128x128/apps/local.jarvis.monitor.png"
link_file="$HOME/.local/bin/jarvis-monitor"
for target in "$app_dir" "$entry_file" "$icon_file" "$link_file"; do
  if [[ -e "$target" || -L "$target" ]]; then
    printf 'Instalação interrompida para preservar arquivo existente: %s\n' "$target" >&2
    exit 1
  fi
done
temp_dir="$(mktemp -d /tmp/jarvis-install.XXXXXXXX)"
trap 'rm -rf -- "$temp_dir"' EXIT
dpkg-deb --extract -- "$deb_file" "$temp_dir"
install -Dm755 "$temp_dir/usr/bin/jarvis-monitor" "$app_dir/jarvis-monitor"
install -Dm644 "$temp_dir/usr/share/icons/hicolor/128x128/apps/jarvis-monitor.png" "$icon_file"
license_notice="$temp_dir/usr/share/doc/jarvis-monitor/copyright"
if [[ -f "$license_notice" && ! -L "$license_notice" ]]; then
  extraction_dir="$(realpath -e -- "$temp_dir")"
  if resolved_notice="$(realpath -e -- "$license_notice")" &&
      [[ "$resolved_notice" == "$extraction_dir/"* ]]; then
    install -m644 -- "$resolved_notice" "$app_dir/LICENSE"
  fi
fi
mkdir -p -- "$(dirname -- "$entry_file")" "$(dirname -- "$link_file")"
ln -s -- "$app_dir/jarvis-monitor" "$link_file"
cat > "$entry_file" <<DESKTOP
[Desktop Entry]
Type=Application
Name=JARVIS Monitor
Comment=Monitor de hardware local somente leitura
Exec="$app_dir/jarvis-monitor"
Icon=$icon_file
Terminal=false
DBusActivatable=false
Categories=System;Monitor;
StartupWMClass=jarvis-monitor
DESKTOP
if command -v update-desktop-database >/dev/null; then
  update-desktop-database "$HOME/.local/share/applications"
fi
printf 'Instalado para este usuário: %s\nMenu: JARVIS Monitor\n' "$app_dir/jarvis-monitor"
