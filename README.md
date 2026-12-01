# Offiz Standalone 0.2.5 — código histórico

**Para instalar o Offiz atual no Windows ou Mac, entre na sua conta.** [Downloads do Offiz](https://offiz.com.br/conta/downloads)

Este repositório preserva a versão 0.2.5 do cliente conectado e sua receita manual de empacotamento. Na versão descrita abaixo, a janela carregava o site e o motor local executava tarefas com o Claude Code do cliente. O aplicativo atual usa interface, backend e dados no computador da pessoa.

```
Máquina do cliente                          Servidor (Coolify)
┌─────────────────────────────┐            ┌─────────────────────────────┐
│ Offiz Standalone (Electron)  │            │ backend (API + fila + dados)│
│ ├─ Janela = o SITE (espelho) │◀──HTTPS───▶│ ├─ /api/v1 (site + pareamento)
│ └─ Motor local (worker)      │            │ └─ /internal (claim/eventos/ │
│    ├─ claim → workspace.zip  │            │     workspace.zip/upload)    │
│    ├─ Claude Code CLI (login │            └─────────────────────────────┘
│    │   do CLIENTE, skip-perm)│
│    └─ upload outputs+memoria │
└─────────────────────────────┘
```

## Fluxo do cliente na versão 0.2.5

1. **Login no site** — a janela principal É o site; entra com e-mail/senha normais.
2. **Parear** — painel *Motor local* (menu ⚙️ ou `Ctrl+M`) → "Parear com o site".
   O app lê a sessão do site, descobre as organizações do usuário e troca por um
   token de worker escopado (`offiz_wk_…`, guardado cifrado via safeStorage).
   Só **dono/admin** da organização pode parear.
3. **Conectar o Claude** — botão "Conectar Claude": roda `claude auth login
   --claudeai` invisível, captura a URL do OAuth e abre o navegador; o callback
   conclui sozinho (sem colar código). Fallbacks: terminal visível (`wt`/cmd no
   Windows) e `claude setup-token`.

Ligou o motor → as tarefas enviadas pelo site (org em `motor_modo = "cli"`)
rodam aqui com `--dangerously-skip-permissions` dentro de um workspace isolado
(`userData/workspaces/org-<id>/<office>/`, limpo a cada job).

## Como o motor executa um job

1. `POST /internal/jobs/claim` (X-Worker-Token da org) — o backend só entrega
   jobs **da organização pareada**; o worker cloud, por sua vez, **pula** orgs
   em modo cli (esses jobs só rodam aqui).
2. `GET /internal/jobs/{id}/workspace.zip` — baixa o workspace inteiro
   (office materializado + entrada/ + clientes + memoria/ + knowledge/).
3. Spawna o `claude` local (stream-json headless, mesmo contrato do worker
   cloud); eventos vão ao vivo para o site via `POST /internal/jobs/{id}/events`.
4. Sobe outputs novos + `memoria/` alterada (`POST /internal/jobs/{id}/upload`).
5. `POST /internal/jobs/{id}/finish` — entregas aparecem no site para aprovação.

## Dev

```powershell
npm ci
# apontando para o ambiente local:
$env:OFFIZ_SITE_URL    = "http://localhost:5173"
$env:OFFIZ_BACKEND_URL = "http://localhost:8100"
npm start
```

Config persistida em `%APPDATA%/offiz-standalone/config.json`
As envs acima têm
precedência mas não são gravadas.

## Requisitos do MSIX histórico

| Sistema | Mínimo | Desde |
| --- | --- | --- |
| Windows | 10 versão 1809 ou mais nova, x64 | MSIX |

## Reproduzir o MSIX 0.2.5 manualmente

```powershell
npm ci
npm run dist:win
.\scripts\verify-msix.ps1
```

O Windows usa `dist/Offiz.msix` (x64), gerado pelo MakeAppx a partir dos arquivos Electron. O número do manifesto segue `major + 1`, `minor`, `patch` e `0` para atender à Store. A versão exibida no Offiz segue a versão do aplicativo. Os artefatos Mac continuam DMG e ZIP universais.

- **Bancada.** O comando usa `Offiz.Local` e `CN=Offiz Development` como identidade de teste. Sem certificado, o pacote serve para conferir manifesto e conteúdo. Para instalar fora da Store, assine com um certificado confiável para o Windows e com o mesmo `Publisher` do manifesto.
- **Identidade do pacote.** A receita lê OFFIZ_MSIX_IDENTITY_NAME e OFFIZ_MSIX_PUBLISHER em conjunto. O nome de exibição pode ser informado em OFFIZ_MSIX_PUBLISHER_DISPLAY_NAME. O comando local grava o arquivo na pasta dist.

[Preparar Electron para MSIX e Microsoft Store](https://learn.microsoft.com/pt-br/windows/apps/dev-tools/winapp-cli/guides/electron-packaging) · [Identidade do pacote](https://learn.microsoft.com/pt-br/windows/apps/desktop/modernize/package-identity-overview).

## Segurança

- O token de worker é **escopado à organização** (hash sha256 no banco,
  revogável em Configurações) — não é o token global do cloud.
- O app guarda o token via `safeStorage` (DPAPI no Windows).
- `--dangerously-skip-permissions` roda **na máquina do cliente, no workspace
  da org dele** — deixe isso explícito no onboarding.
- ToS: modo cli usa a assinatura Claude do próprio cliente nos próprios
  escritórios (análogo BYO-CLI do BYOK). Confirmar a política de uso da
  Anthropic antes de vender isso em escala.


## Os dois motores

O app executa tarefas com **Claude Code** (Anthropic — a assinatura de quem
usa, modo `cli`) e, desde a v0.2.3, com **Codex CLI** (OpenAI — org com
`motor_cli=codex`: a chave DELA direto, sem gateway). Quem decide qual CLI
roda cada job é o backend (`motor_cli` no claim); o worker declara a
capacidade `motor_codex`. Instalação do Codex: `npm install -g
@openai/codex@0.150.0` (pin na versão em que o contrato foi validado —
`src/motor/codex-runtime.js` espelha `webapp/worker/codex_proc.py`; mudou
num lado, muda no outro).
