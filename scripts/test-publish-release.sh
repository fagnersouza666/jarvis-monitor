#!/usr/bin/env bash
# Exercita a publicação com pacotes sintéticos e um GitHub CLI local simulado.
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
test_dir="$(mktemp -d /tmp/jarvis-release-test.XXXXXXXX)"
trap 'rm -rf -- "$test_dir"' EXIT

version=2.3.4
tag="v$version"
commit=0123456789abcdef0123456789abcdef01234567
other_commit=9999999999999999999999999999999999999999
package="jarvis-monitor_${version}_amd64.deb"
fixture="$test_dir/fixture"
artifacts="$test_dir/artifacts"
mkdir -p -- "$test_dir/bin" "$test_dir/github" "$fixture/DEBIAN" "$artifacts"
cat > "$fixture/DEBIAN/control" <<CONTROL
Package: jarvis-monitor
Version: $version
Architecture: amd64
Maintainer: Teste <teste@example.invalid>
Description: Pacote sintético para testar a publicação
CONTROL
dpkg-deb --build --root-owner-group "$fixture" "$artifacts/$package" >/dev/null
(cd -- "$artifacts" && sha256sum -- "$package" > SHA256SUMS)

export PATH="$test_dir/bin:$PATH" GH_REPO='fixture/jarvis-monitor' GH_TOKEN='token-sintetico'
export GH_MOCK_STATE="$test_dir/github" GH_MOCK_COMMIT="$commit" GH_MOCK_TAG="$tag"
cat > "$test_dir/bin/gh" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
state="$GH_MOCK_STATE"
release="$state/release.json"
assets="$state/assets.json"
printf '%s\n' "$*" >> "$state/calls"
case "$1 $2" in
  'api --paginate')
    [[ "$3" == --slurp ]]
    case "$4" in
      "repos/$GH_REPO/releases?per_page=100") jq -c '[if . == null then [] else [.] end]' "$release" ;;
      "repos/$GH_REPO/tags?per_page=100") jq -c '[.]' "$state/tags.json" ;;
      "repos/$GH_REPO/releases/42/assets?per_page=100") jq -c '[.]' "$assets" ;;
      *) exit 2 ;;
    esac
    ;;
  'api --method')
    case "$3 $4" in
      "POST repos/$GH_REPO/releases")
        [[ "$(<"$release")" == null && "$5 $6 $7 $8" == "-f tag_name=$GH_MOCK_TAG -f target_commitish=$GH_MOCK_COMMIT" ]]
        [[ " $* " == *' -F draft=true '* ]]
        jq -nc --arg tag "$GH_MOCK_TAG" --arg commit "$GH_MOCK_COMMIT" \
          '{id:42,draft:true,tag_name:$tag,target_commitish:$commit}' > "$release"
        printf 'criar\n' >> "$state/writes"
        cat "$release"
        ;;
      "PATCH repos/$GH_REPO/releases/42")
        [[ " $* " == *' -F draft=false '* ]]
        jq -e '.draft' "$release" >/dev/null
        jq -e 'length == 2' "$assets" >/dev/null
        jq -c '.draft = false' "$release" > "$state/next.json"
        mv -- "$state/next.json" "$release"
        jq -nc --arg tag "$GH_MOCK_TAG" --arg commit "$GH_MOCK_COMMIT" \
          '[{name:$tag,commit:{sha:$commit}}]' > "$state/tags.json"
        printf 'publicar\n' >> "$state/writes"
        printf 'https://github.com/fixture/jarvis-monitor/releases/tag/%s\n' "$GH_MOCK_TAG"
        ;;
      "DELETE repos/$GH_REPO/releases/assets/"*)
        id="${4##*/}"
        jq -e '.draft' "$release" >/dev/null
        jq -e --argjson id "$id" 'any(.[]; .id == $id and .state == "starter" and .size == 0)' "$assets" >/dev/null
        jq -c --argjson id "$id" 'map(select(.id != $id))' "$assets" > "$state/next.json"
        mv -- "$state/next.json" "$assets"
        printf 'remover marcador %s\n' "$id" >> "$state/writes"
        ;;
      *) exit 2 ;;
    esac
    ;;
  'release upload')
    [[ "$3" == "$GH_MOCK_TAG" && "$5 $6" == "--repo $GH_REPO" && $# -eq 6 ]]
    jq -e '.draft' "$release" >/dev/null
    file="$4"
    hash="$(sha256sum -- "$file")"
    jq -ec --arg name "$file" --arg digest "sha256:${hash%% *}" \
      'if any(.[]; .name == $name) then error("Anexo duplicado")
       else . + [{name:$name,state:"uploaded",digest:$digest}] end' "$assets" > "$state/next.json"
    mv -- "$state/next.json" "$assets"
    printf 'enviar %s\n' "$file" >> "$state/writes"
    ;;
  "api repos/$GH_REPO/releases/42")
    if [[ -f "$state/publish-on-next-check" ]]; then
      rm -- "$state/publish-on-next-check"
      jq -c '.draft = false' "$release" > "$state/next.json"
      mv -- "$state/next.json" "$release"
    fi
    cat "$release"
    ;;
  *) exit 2 ;;
esac
MOCK
chmod +x "$test_dir/bin/gh"

resetar() {
  printf 'null\n' > "$GH_MOCK_STATE/release.json"
  printf '[]\n' > "$GH_MOCK_STATE/tags.json"
  printf '[]\n' > "$GH_MOCK_STATE/assets.json"
  : > "$GH_MOCK_STATE/calls"
  : > "$GH_MOCK_STATE/writes"
}

rascunho() {
  jq -nc --arg tag "$tag" --arg commit "$1" '{id:42,draft:true,tag_name:$tag,target_commitish:$commit}' \
    > "$GH_MOCK_STATE/release.json"
}

executar() {
  bash "$project_dir/scripts/publish-release.sh" "$version" "$commit" "$artifacts" > "$test_dir/result" 2>&1
}

recusar() {
  if executar; then
    printf 'Esperava que a publicação fosse recusada: %s\n' "$1" >&2
    exit 1
  fi
  grep -Fq -- "$1" "$test_dir/result"
  test ! -s "$GH_MOCK_STATE/writes"
}

resetar
executar || { cat "$test_dir/result" >&2; exit 1; }
printf 'criar\nenviar %s\nenviar SHA256SUMS\npublicar\n' "$package" | cmp -s - "$GH_MOCK_STATE/writes"
: > "$GH_MOCK_STATE/writes"
executar
grep -Fq 'já publicada' "$test_dir/result"
test ! -s "$GH_MOCK_STATE/writes"
jq -nc --arg tag "$tag" --arg commit "$other_commit" '[{name:$tag,commit:{sha:$commit}}]' > "$GH_MOCK_STATE/tags.json"
recusar 'já aponta para outro commit'
printf '[]\n' > "$GH_MOCK_STATE/tags.json"
recusar 'A tag da release publicada'

resetar
rascunho "$commit"
checksum="$(cd -- "$artifacts" && sha256sum -- "$package")"
jq -nc --arg name "$package" --arg digest "sha256:${checksum%% *}" \
  '[{name:$name,state:"uploaded",digest:$digest}]' > "$GH_MOCK_STATE/assets.json"
executar || { cat "$test_dir/result" >&2; exit 1; }
printf 'enviar SHA256SUMS\npublicar\n' | cmp -s - "$GH_MOCK_STATE/writes"

resetar
rascunho "$commit"
checksum="$(cd -- "$artifacts" && sha256sum -- SHA256SUMS)"
jq -nc --arg name "$package" --arg digest "sha256:${checksum%% *}" \
  '[{id:17,name:$name,state:"starter",size:0}, {name:"SHA256SUMS",state:"uploaded",digest:$digest}]' \
  > "$GH_MOCK_STATE/assets.json"
executar || { cat "$test_dir/result" >&2; exit 1; }
printf 'remover marcador 17\nenviar %s\npublicar\n' "$package" | cmp -s - "$GH_MOCK_STATE/writes"

resetar
rascunho "$commit"
jq -nc --arg name "$package" '[{id:17,name:$name,state:"starter",size:12}]' > "$GH_MOCK_STATE/assets.json"
recusar 'não corresponde ao artefato validado'

resetar
rascunho "$commit"
jq -nc --arg name "$package" '[{id:"17",name:$name,state:"starter",size:0}]' > "$GH_MOCK_STATE/assets.json"
recusar 'não corresponde ao artefato validado'

resetar
rascunho "$other_commit"
recusar 'deixou de ser um rascunho deste commit'

resetar
jq -nc --arg tag "$tag" --arg commit "$other_commit" '[{name:$tag,commit:{sha:$commit}}]' > "$GH_MOCK_STATE/tags.json"
recusar 'já aponta para outro commit'

resetar
rascunho "$commit"
jq -nc --arg name "$package" '[{name:$name,state:"uploaded",digest:"sha256:incorreto"}]' > "$GH_MOCK_STATE/assets.json"
recusar 'não corresponde ao artefato validado'

resetar
rascunho "$commit"
touch -- "$GH_MOCK_STATE/publish-on-next-check"
recusar 'deixou de ser um rascunho deste commit'

resetar
printf '\n' >> "$artifacts/SHA256SUMS"
recusar 'SHA256SUMS deve corresponder exatamente'
test ! -s "$GH_MOCK_STATE/calls"

resetar
sed -i 's/^Version: .*/Version: 9.9.9/' "$fixture/DEBIAN/control"
dpkg-deb --build --root-owner-group "$fixture" "$artifacts/$package" >/dev/null
(cd -- "$artifacts" && sha256sum -- "$package" > SHA256SUMS)
recusar 'Os metadados Debian não correspondem'
test ! -s "$GH_MOCK_STATE/calls"

printf 'Publicação, retentativas e recusas verificadas com GitHub simulado.\n'
