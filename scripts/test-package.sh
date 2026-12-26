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
mkdir -p -- "$fixture/DEBIAN" "$fixture/usr/bin" "$fixture/$media_dir" \
  "$fixture/usr/share/applications" "$fixture/$(dirname -- "$icon_path")" \
  "$target_dir/release/bundle/deb" "$copy/scripts"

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

dpkg-deb --build --root-owner-group "$fixture" \
  "$target_dir/release/bundle/deb/JARVIS Monitor_${version}_amd64.deb"
cp -- "$project_dir/scripts/package-deb.sh" "$copy/scripts/"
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
entry="$unpacked/usr/share/applications/local.jarvis.Monitor.desktop"
desktop-file-validate "$entry"
grep -qx 'DBusActivatable=false' "$entry"
test ! -e "$unpacked/usr/share/applications/JARVIS Monitor.desktop"
test "$(dpkg-deb -f "$package_file" Depends)" = 'libwebkit2gtk-4.1-0, libgtk-3-0'
# O conteúdo instalado tem dez diretórios e quatro arquivos menores que 1 KiB.
test "$(dpkg-deb -f "$package_file" Installed-Size)" = 14
(
  cd "$unpacked"
  test "$(wc -l < DEBIAN/md5sums)" -eq 4
  md5sum --strict -c DEBIAN/md5sums
)
(
  cd "$copy/release"
  sha256sum --strict -c SHA256SUMS
)
