#!/usr/bin/env bash
# Ajusta o identificador do atalho e prepara o pacote para instalação.
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
version="$(<"$project_dir/VERSION")"
if [[ ! "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
  printf 'Versão inválida em VERSION. Use o formato X.Y.Z.\n' >&2
  exit 1
fi
source_deb="${CARGO_TARGET_DIR:-$project_dir/target}/release/bundle/deb/JARVIS Monitor_${version}_amd64.deb"
package_name="jarvis-monitor_${version}_amd64.deb"
if [[ "$(dpkg-deb --field -- "$source_deb" Version)" != "$version" ]]; then
  printf 'A versão do pacote gerado difere de VERSION (%s).\n' "$version" >&2
  exit 1
fi
temp_dir="$(mktemp -d /tmp/jarvis-package.XXXXXXXX)"
trap 'rm -rf -- "$temp_dir"' EXIT
dpkg-deb -R "$source_deb" "$temp_dir/package"
license_notice="$temp_dir/package/usr/share/doc/jarvis-monitor/copyright"
if [[ ! -f "$license_notice" || -L "$license_notice" ]] ||
    ! cmp -s -- "$project_dir/LICENSE" "$license_notice"; then
  printf 'O aviso de licença do pacote deve reproduzir o arquivo LICENSE do projeto.\n' >&2
  exit 1
fi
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
dpkg-deb --build --root-owner-group "$temp_dir/package" "$project_dir/release/$package_name"
(
  cd "$project_dir/release"
  sha256sum "$package_name" > SHA256SUMS
)
