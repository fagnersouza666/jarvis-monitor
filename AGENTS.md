# Repository Guidelines

O JARVIS Monitor é um aplicativo Tauri empacotado para Ubuntu 26.04 LTS amd64. Mantenha a coleta local, somente leitura e sem privilégios de administrador.

## Estrutura do projeto

- `telemetry/src/lib.rs` coleta métricas do Linux. Após editar a lista de serviços em `services.json`, recompile o aplicativo para incorporar as alterações.
- `src-tauri/src/main.rs` gerencia a janela e expõe a última amostra pelo comando IPC `metrics`. Os ícones ficam em `src-tauri/icons/`.
- Edite o HTML, o CSS e o TypeScript em `ui/`. A compilação regenera `web-dist/`.
- `scripts/` contém os scripts de compilação, empacotamento e instalação.

## Desenvolvimento e compilação

Consulte os pré-requisitos do Ubuntu no [README](README.md#requisitos). Use o Rust de `rust-toolchain.toml`, o Node de `.nvmrc` e a versão de npm declarada em `package.json`. Execute os comandos na raiz.

- `npm ci --ignore-scripts` instala as dependências do arquivo de bloqueio.
- `npm run build:ui` compila o TypeScript e copia o HTML e o CSS.
- `bash scripts/build-release.sh` compila o aplicativo com o lockfile Cargo e gera o pacote `.deb` e sua soma de verificação em `release/`.
- `bash scripts/test-package.sh` verifica a normalização e as somas de um `.deb` sintético.
- `./target/release/jarvis-monitor` abre o executável compilado sem instalá-lo.

## Estilo de código

Em Rust, use quatro espaços, funções em `snake_case` e tipos em `PascalCase`. Em TypeScript, use dois espaços, aspas simples e funções em `camelCase`, como `setText`. Siga os comandos de `cargo fmt` e `cargo clippy` do [README](README.md#testes-e-verificações).

## Testes

Execute `npm run check:ui` para verificar os tipos e `npm run test:rust` para testar o coletor. Adicione casos com `#[test]` em `telemetry/src/tests.rs`. Use dados sintéticos e nomes que descrevam o comportamento esperado, como `cpu_reset_missing_and_zero_delta_are_unavailable`.

Ao alterar a interface, confira os dois painéis, a navegação e a falha de IPC. Verifique se métricas ausentes aparecem como indisponíveis, sem virar zero.

## Versionamento

Antes de entregar uma mudança no aplicativo ou nas suas dependências, escolha o maior impacto do PR e execute uma vez `npm run version:bump -- <tipo>`. Use `patch` para correções e atualizações de bibliotecas (`1.0.0` → `1.0.1`), `minor` para novas funcionalidades (`1.0.0` → `1.1.0`) e `major` para mudanças grandes e perceptíveis (`1.0.0` → `2.0.0`). Inclua a atualização de versão no mesmo PR. Em revisões do mesmo PR, incremente novamente somente se a versão da base avançar ou se for preciso reclassificar a entrega. Nesses casos, reaplique o incremento a partir da versão da base.

Use `VERSION` como referência. O comando de incremento sincroniza os manifests e lockfiles. Rode `npm run version:check` para verificar a consistência.

Quando um PR que altera `VERSION` é mesclado na `main`, o workflow de release testa, compila e publica o `.deb` e o `SHA256SUMS` do commit correspondente. Acompanhe a execução no GitHub Actions. Em caso de falha na publicação, reexecute apenas o job que falhou para reutilizar o pacote verificado.

## Commits e pull requests

Siga o histórico com títulos curtos em português e verbo no presente, como `Adiciona teste para sensor ausente`. No PR, descreva a mudança, informe os testes executados e vincule a issue quando houver. Para mudanças visuais, inclua capturas sem nomes de processos, PIDs ou caminhos pessoais.

## Licença

Preserve o texto da [licença MIT](LICENSE) e o aviso de copyright com o endereço do repositório nas distribuições do material original. Consulte [THIRD_PARTY.md](THIRD_PARTY.md) para os termos de componentes de terceiros.

## Instruções para agentes

<!-- codebase-memory-mcp:start -->
Use a skill `codebase-memory` para explorar a estrutura do código.
<!-- codebase-memory-mcp:end -->
