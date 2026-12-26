#!/usr/bin/env bash
# Ajusta o identificador do atalho e prepara o pacote para instalação.
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source_deb="${CARGO_TARGET_DIR:-$project_dir/target}/release/bundle/deb/JARVIS Monitor_1.0.1_amd64.deb"
temp_dir="$(mktemp -d /tmp/jarvis-package.XXXXXXXX)"
trap 'rm -rf -- "$temp_dir"' EXIT
dpkg-deb -R "$source_deb" "$temp_dir/package"
entry_dir="$temp_dir/package/usr/share/applications"
mv -- "$entry_dir/JARVIS Monitor.desktop" "$entry_dir/local.jarvis.Monitor.desktop"
sed -i '/^Terminal=false$/a DBusActivatable=false' "$entry_dir/local.jarvis.Monitor.desktop"
desktop-file-validate "$entry_dir/local.jarvis.Monitor.desktop"
(
  cd "$temp_dir/package"
  # O Tauri inclui este plugin no pacote mesmo com o protocolo asset desativado.
  app_lib_dir='usr/lib/JARVIS Monitor'
  media_dir="$app_lib_dir/gstreamer-1.0"
  find usr -path "$media_dir/libgsttauriasset.so" ! -type d -delete -o \
    -type d -empty \( -path "$media_dir" -o -path "$app_lib_dir" -o -path usr/lib \) -delete

  installed_size="$(find . -mindepth 1 -path './DEBIAN' -prune -o -printf '%y %s\n' |
    awk '{ total += ($1 == "f" ? int(($2 + 1023) / 1024) : 1) } END { printf "%.0f\n", total }')"
  sed -i "s/^Installed-Size:.*/Installed-Size: $installed_size/" DEBIAN/control
  find usr -type f -print0 | sort -z | xargs -0 md5sum > DEBIAN/md5sums
)
mkdir -p "$project_dir/release"
dpkg-deb --build --root-owner-group "$temp_dir/package" "$project_dir/release/jarvis-monitor_1.0.1_amd64.deb"
(
  cd "$project_dir/release"
  sha256sum jarvis-monitor_1.0.1_amd64.deb > SHA256SUMS
)
