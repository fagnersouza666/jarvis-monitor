#!/usr/bin/env bash
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
test_dir="$(mktemp -d /tmp/jarvis-package-test.XXXXXXXX)"
trap 'rm -rf -- "$test_dir"' EXIT

fixture="$test_dir/fixture"
target_dir="$test_dir/target"
copy="$test_dir/projeto"
version='2.3.4'
media_dir='usr/lib/JARVIS Monitor/gstreamer-1.0'
icon_path=usr/share/icons/hicolor/128x128/apps/jarvis-monitor.png
license_path=usr/share/doc/jarvis-monitor/copyright
mkdir -p -- "$fixture/DEBIAN" "$fixture/usr/bin" "$fixture/$media_dir" \
  "$fixture/usr/share/applications" "$fixture/$(dirname -- "$icon_path")" \
  "$fixture/$(dirname -- "$license_path")" "$target_dir/release/bundle/deb" "$copy/scripts"

cat > "$fixture/DEBIAN/control" <<CONTROL
Package: jarvis-monitor
Version: $version
Architecture: amd64
Maintainer: Teste <teste@example.invalid>
Installed-Size: 999
Depends: libwebkit2gtk-4.1-0, libgtk-3-0
Description: Pacote sintético para testar a normalização
CONTROL
cat > "$fixture/usr/share/applications/JARVIS Monitor.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=JARVIS Monitor
Exec=jarvis-monitor
Icon=jarvis-monitor
Terminal=false
Categories=System;Monitor;
DESKTOP
printf '#!/bin/sh\nexit 0\n' > "$fixture/usr/bin/jarvis-monitor"
chmod 755 "$fixture/usr/bin/jarvis-monitor"
printf 'ícone sintético\n' > "$fixture/$icon_path"
printf 'plugin de teste\n' > "$fixture/$media_dir/libgsttauriasset.so"
printf 'arquivo a preservar\n' > "$fixture/usr/lib/JARVIS Monitor/aviso.txt"
cp -- "$project_dir/LICENSE" "$fixture/$license_path"

tauri_package="$target_dir/release/bundle/deb/JARVIS Monitor_${version}_amd64.deb"
dpkg-deb --build --root-owner-group "$fixture" "$tauri_package"
cp -- "$project_dir/scripts/package-deb.sh" "$copy/scripts/"
cp -- "$project_dir/LICENSE" "$copy/LICENSE"
printf '%s\n' "$version" > "$copy/VERSION"
CARGO_TARGET_DIR="$target_dir" bash "$copy/scripts/package-deb.sh"

package_file="$copy/release/jarvis-monitor_${version}_amd64.deb"
test "$(dpkg-deb -f "$package_file" Version)" = "$version"
unpacked="$test_dir/pacote"
dpkg-deb -R "$package_file" "$unpacked"
if [[ -e "$unpacked/$media_dir" ]]; then
  printf 'O diretório do plugin de mídia ainda está no pacote.\n' >&2
  exit 1
fi
test -x "$unpacked/usr/bin/jarvis-monitor"
cmp -- "$fixture/usr/bin/jarvis-monitor" "$unpacked/usr/bin/jarvis-monitor"
cmp -- "$fixture/$icon_path" "$unpacked/$icon_path"
cmp -- "$fixture/usr/lib/JARVIS Monitor/aviso.txt" "$unpacked/usr/lib/JARVIS Monitor/aviso.txt"
cmp -- "$project_dir/LICENSE" "$unpacked/$license_path"
entry="$unpacked/usr/share/applications/local.jarvis.Monitor.desktop"
desktop-file-validate "$entry"
grep -qx 'DBusActivatable=false' "$entry"
test ! -e "$unpacked/usr/share/applications/JARVIS Monitor.desktop"
test "$(dpkg-deb -f "$package_file" Depends)" = 'libwebkit2gtk-4.1-0, libgtk-3-0'
# O conteúdo instalado tem doze diretórios, quatro arquivos menores que 1 KiB e a licença.
license_size="$(wc -c < "$project_dir/LICENSE")"
test "$(dpkg-deb -f "$package_file" Installed-Size)" -eq "$((16 + (license_size + 1023) / 1024))"
(
  cd "$unpacked"
  test "$(wc -l < DEBIAN/md5sums)" -eq 5
  md5sum --strict -c DEBIAN/md5sums
)
(
  cd "$copy/release"
  sha256sum --strict -c SHA256SUMS
)

licensed_home="$test_dir/usuario-com-licenca"
legacy_home="$test_dir/usuario-sem-licenca"
env HOME="$licensed_home" bash "$project_dir/scripts/install-user.sh" "$package_file"
cmp -- "$project_dir/LICENSE" "$licensed_home/.local/lib/jarvis-monitor/$version/LICENSE"

rm -- "$fixture/$license_path"
legacy_package="$test_dir/legado.deb"
dpkg-deb --build --root-owner-group "$fixture" "$legacy_package"
env HOME="$legacy_home" bash "$project_dir/scripts/install-user.sh" "$legacy_package"
test -x "$legacy_home/.local/lib/jarvis-monitor/$version/jarvis-monitor"
test ! -e "$legacy_home/.local/lib/jarvis-monitor/$version/LICENSE"

printf 'Aviso divergente\n' > "$fixture/$license_path"
dpkg-deb --build --root-owner-group "$fixture" "$tauri_package"
if CARGO_TARGET_DIR="$target_dir" bash "$copy/scripts/package-deb.sh" 2> "$test_dir/licenca.log"; then
  printf 'O normalizador aceitou um pacote com aviso de licença divergente.\n' >&2
  exit 1
fi
grep -Fq 'O aviso de licença do pacote deve reproduzir o arquivo LICENSE do projeto.' "$test_dir/licenca.log"
