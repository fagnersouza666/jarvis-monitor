# Repository Guidelines

O JARVIS Monitor é um aplicativo Tauri para Ubuntu. Mantenha a coleta local, somente leitura e sem privilégios de administrador.

## Estrutura do projeto

- `telemetry/src/lib.rs` coleta métricas do Linux. Após editar a lista de serviços em `services.json`, recompile o aplicativo para incorporar as alterações.
- `src-tauri/src/main.rs` gerencia a janela e expõe a última amostra pelo comando IPC `metrics`. Os ícones ficam em `src-tauri/icons/`.
- Edite o HTML, o CSS e o TypeScript em `ui/`. A compilação regenera `web-dist/`.
- `scripts/` contém os scripts de compilação, empacotamento e instalação.

## Desenvolvimento e compilação

Consulte os pré-requisitos do Ubuntu no [README](README.md#requisitos). Execute os comandos na raiz.

- `npm ci --ignore-scripts` instala as dependências do arquivo de bloqueio.
- `npm run build:ui` compila o TypeScript e copia o HTML e o CSS.
- `bash scripts/build-release.sh` compila o aplicativo e gera o pacote `.deb` e sua soma de verificação em `release/`.
- `./target/release/jarvis-monitor` abre o executável compilado sem instalá-lo.

## Estilo de código

Em Rust, use quatro espaços, funções em `snake_case` e tipos em `PascalCase`. Em TypeScript, use dois espaços, aspas simples e funções em `camelCase`, como `setText`. Siga os comandos de `cargo fmt` e `cargo clippy` do [README](README.md#testes-e-verificações).

## Testes

Execute `npm run check:ui` para verificar os tipos e `npm run test:rust` para testar o coletor. Adicione casos com `#[test]` em `telemetry/src/tests.rs`. Use dados sintéticos e nomes que descrevam o comportamento esperado, como `cpu_reset_missing_and_zero_delta_are_unavailable`.

Ao alterar a interface, confira os dois painéis, a navegação e a falha de IPC. Verifique se métricas ausentes aparecem como indisponíveis, sem virar zero.

## Commits e pull requests

Siga o histórico com títulos curtos em português e verbo no presente, como `Adiciona teste para sensor ausente`. No PR, descreva a mudança, informe os testes executados e vincule a issue quando houver. Para mudanças visuais, inclua capturas sem nomes de processos, PIDs ou caminhos pessoais.

## Instruções para agentes

<!-- codebase-memory-mcp:start -->
Use a skill `codebase-memory` para explorar a estrutura do código.
<!-- codebase-memory-mcp:end -->
