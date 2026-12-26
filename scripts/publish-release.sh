#!/usr/bin/env bash
# Publica apenas o pacote validado para o commit que executou o build.
set -euo pipefail

falhar() {
  printf '%s\n' "$1" >&2
  exit 1
}

[[ $# -eq 3 ]] || falhar 'Use publish-release.sh <versão> <SHA do commit> <diretório de artefatos>.'
version="$1"
commit="$2"
version_pattern='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
[[ "$version" =~ $version_pattern ]] || falhar 'A versão deve estar no formato X.Y.Z.'
[[ "$commit" =~ ^[a-f0-9]{40}$ ]] || falhar 'Informe o SHA completo do commit.'
[[ "${GH_REPO:-}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ && -n "${GH_TOKEN:-}" ]] ||
  falhar 'Defina GH_REPO e GH_TOKEN para a publicação no GitHub.'

cd -- "$3"
tag="v$version"
package="jarvis-monitor_${version}_amd64.deb"
for file in "$package" SHA256SUMS; do
  [[ -f "$file" && ! -L "$file" ]] || falhar "Artefato ausente ou inválido: $file."
done
[[ "$(dpkg-deb --field -- "$package" Package)" == jarvis-monitor &&
   "$(dpkg-deb --field -- "$package" Architecture)" == amd64 &&
   "$(dpkg-deb --field -- "$package" Version)" == "$version" ]] ||
  falhar 'Os metadados Debian não correspondem ao pacote e à versão esperados.'

package_checksum="$(sha256sum -- "$package")"
cmp -s -- SHA256SUMS <(printf '%s\n' "$package_checksum") ||
  falhar 'SHA256SUMS deve corresponder exatamente ao pacote desta versão.'
manifest_checksum="$(sha256sum -- SHA256SUMS)"
declare -A digests=(["$package"]="sha256:${package_checksum%% *}" [SHA256SUMS]="sha256:${manifest_checksum%% *}")

api="repos/$GH_REPO"
release="$(gh api --paginate --slurp "$api/releases?per_page=100" |
  jq -c --arg tag "$tag" 'flatten(1) | map(select(.tag_name == $tag)) |
    if length > 1 then error("Mais de uma release para a tag") else .[0] end')"

verificar_tag() {
  local target
  target="$(gh api --paginate --slurp "$api/tags?per_page=100" |
    jq -r --arg tag "$tag" 'flatten(1) | map(select(.name == $tag).commit.sha) | .[0] // ""')"
  [[ -z "$target" || "$target" == "$commit" ]] || falhar "A tag $tag já aponta para outro commit."
  [[ "${1:-}" != obrigatoria || -n "$target" ]] || falhar "A tag da release publicada ($tag) está ausente."
}

if jq -e '.draft == false' <<< "$release" >/dev/null; then
  verificar_tag obrigatoria
  printf 'Release %s já publicada.\n' "$tag"
  exit 0
fi

verificar_tag
if [[ "$release" == null ]]; then
  notes="$(printf 'Pacote para Ubuntu 26.04 LTS amd64.\n\n- `%s`\n- `SHA256SUMS`\n\nVerifique o pacote com `sha256sum -c SHA256SUMS`.\n' "$package")"
  release="$(gh api --method POST "$api/releases" \
    -f "tag_name=$tag" -f "target_commitish=$commit" -f "name=JARVIS Monitor $version" \
    -F draft=true -f "body=$notes")"
fi

release_id="$(jq -er '.id | select(type == "number")' <<< "$release")"

verificar_rascunho() {
  local state
  state="$(gh api "$api/releases/$release_id")"
  jq -e --arg tag "$tag" --arg commit "$commit" \
    '.draft == true and .tag_name == $tag and .target_commitish == $commit' \
    <<< "$state" >/dev/null || falhar "A release $tag deixou de ser um rascunho deste commit."
}

anexos_do_rascunho() {
  gh api --paginate --slurp "$api/releases/$release_id/assets?per_page=100" | jq -c 'flatten(1)'
}

verificar_anexo() {
  local name="$1" digest="$2"
  jq -e --arg name "$name" --arg digest "$digest" \
    'map(select(.name == $name)) | length == 1 and .[0].state == "uploaded" and .[0].digest == $digest' \
    <<< "$assets" >/dev/null || falhar "O anexo $name não corresponde ao artefato validado."
}

id_upload_interrompido() {
  jq -r --arg name "$1" 'map(select(.name == $name)) |
    if length == 1 and .[0].state == "starter" and .[0].size == 0 and (.[0].id | type) == "number"
    then .[0].id else "" end' <<< "$assets"
}

verificar_rascunho
assets="$(anexos_do_rascunho)"
jq -e --arg package "$package" 'all(.[]; .name == $package or .name == "SHA256SUMS")' \
  <<< "$assets" >/dev/null || falhar "O rascunho de $tag contém anexos inesperados."
for file in "$package" SHA256SUMS; do
  if jq -e --arg name "$file" 'any(.[]; .name == $name)' <<< "$assets" >/dev/null; then
    starter_id="$(id_upload_interrompido "$file")"
    if [[ ! "$starter_id" =~ ^[1-9][0-9]*$ ]]; then
      verificar_anexo "$file" "${digests[$file]}"
      continue
    fi
    # Um erro de upload pode deixar um marcador vazio no rascunho.
    assets="$(anexos_do_rascunho)"
    [[ "$(id_upload_interrompido "$file")" == "$starter_id" ]] ||
      falhar "O marcador de $file mudou durante a retentativa."
    verificar_rascunho
    gh api --method DELETE "$api/releases/assets/$starter_id" >/dev/null
  fi
  verificar_rascunho
  gh release upload "$tag" "$file" --repo "$GH_REPO"
done

assets="$(anexos_do_rascunho)"
jq -e 'length == 2' <<< "$assets" >/dev/null || falhar 'O rascunho deve conter exatamente dois anexos.'
for file in "$package" SHA256SUMS; do
  verificar_anexo "$file" "${digests[$file]}"
done
verificar_tag
verificar_rascunho
gh api --method PATCH "$api/releases/$release_id" -F draft=false -f make_latest=legacy --jq '.html_url'
