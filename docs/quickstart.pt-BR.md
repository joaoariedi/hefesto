# Guia rápido

Esta página leva você de um hefesto instalado até o trabalho saindo: prepare um projeto e escolha uma de duas formas
de trabalhar — **uma sessão** ou **quatro ou mais sessões**. Toda decisão — aprovar um plano, responder uma pergunta,
pedir mudanças — é um formulário numa sessão só, a orchestrator; nada é copiado entre sessões. Linux, macOS e Windows
(WSL) — instale pela página do seu sistema (em inglês): [Linux](install-linux.md) · [macOS](install-macos.md) ·
[Windows (WSL)](install-windows.md). A referência de instalação e configuração, em inglês, é o
[`install.md`](install.md); para o Claude guiar você, [`SETUP.md`](../SETUP.md).

*In English: [`quickstart.md`](quickstart.md).*

> **Como digitar os comandos.** O Claude Code dá aos comandos de um plugin o nome do plugin, então todo comando do
> hefesto é digitado com o prefixo `hefesto:`: `/hefesto:hef.orchestrate`, `/hefesto:hef.ship`, `/hefesto:hef.doctor`.
> Digite `/hefesto:` no prompt para ver todos. Todo comando desta documentação está escrito assim, pronto para colar.

## 1. Antes de começar

Instale o hefesto primeiro: [Linux](install-linux.md) · [macOS](install-macos.md) · [Windows (WSL)](install-windows.md).
Cada página lista as ferramentas, o único comando de instalação e a conferência.

## 2. Instalar ou atualizar o hefesto

O comando `install.sh` da página do seu sistema instala o hefesto e também o atualiza (acrescente `--lang pt` para o
assistente falar português).

**Depois de atualizar**, em todo projeto preparado para o hefesto, rode a preparação de novo na pasta principal dele
e reinicie as sessões do Claude Code dele:

```bash
bash ~/.claude-framework/hooks/hefesto-setup.sh            # acrescente --lanes num projeto de quatro sessões
```

As primeiras linhas de uma sessão de um projeto de quatro sessões avisam quando for preciso; numa sessão só, o
`/hefesto:hef.orchestrate` para e diz o comando. O que mudou entre as releases: [Notas de atualização](#notas-de-atualização)
abaixo.

## 3. Uma sessão ou quatro ou mais sessões?

|  | **Uma sessão** | **Quatro ou mais sessões** |
|---|---|---|
| Para | experimentos, projetos pequenos, uma feature por vez | um fluxo contínuo de RFCs e correções |
| Sessões abertas | uma: a orchestrator | a orchestrator + planner, builder e deployer — e mais builders com `orchestrate.max_builders` |
| Quem roda as etapas | sessões em segundo plano que a orchestrator abre | as três sessões de etapa, chamadas pela orchestrator |
| Preparação | `hefesto-setup.sh` | `hefesto-setup.sh --lanes` |

Comece com uma sessão; o mesmo projeto pode ganhar as outras três depois (rode a preparação com `--lanes`).

## 4. Prepare o projeto

O hefesto trabalha num repositório git com um remoto no GitHub: a builder abre pull requests com o `gh` e a deployer
acompanha a CI deles. Rode antes a preparação da sua escolha — o passo 1 da seção 5 ou 6 — assim que a pasta for um
repositório git: ela grava a regra que deixa o ajudante do hefesto rodar sem pedido de permissão (antes dela, cada
chamada do ajudante pergunta; aprovar é seguro).

**Um projeto que você já tem:**

1. Abra um terminal na pasta principal dele (o checkout principal, não um worktree).
2. Se ele ainda não tem `.specify/`, abra o `claude` ali e rode `/hefesto:hef.init` (a pasta de specs e um esqueleto
   de constituição), depois `/hefesto:hef.constitution` (as regras do seu projeto). Faça commit da `.specify/`.
3. Opcional: `/hefesto:hef.baseline` escreve specs para o código que já existe, antes de você mudá-lo.
4. Um quadro que você já tem (uma pasta `tasks/`, um arquivo de backlog, um GitHub Project) é adotado, não
   substituído: o primeiro `/hefesto:hef.orchestrate` lista o que encontrou e pergunta qual usar.
5. Um repositório com vários apps (`backend/`, `apps/web/`)? Dê a cada um a sua `.specify/`; veja o
   [`install.md`](install.md) §7, passo 15.

**Um projeto novo:**

```bash
mkdir meuproduto && cd meuproduto
git init -b main && git commit --allow-empty -m "start"
gh repo create meuproduto --private --source . --push
```

Rode a preparação (seção 5 ou 6, passo 1), depois abra o `claude` nessa pasta, rode `/hefesto:hef.init`, depois `/hefesto:hef.constitution`, e faça commit da
`.specify/`. O primeiro `/hefesto:hef.orchestrate` cria o quadro (uma pasta `tasks/`, a `docs/rfcs/` e o `.claude/project-status.json`).

## 5. Uma sessão

1. **Prepare o projeto uma vez** — num terminal, na pasta principal do projeto:
   ```bash
   bash ~/.claude-framework/hooks/hefesto-setup.sh
   ```
   `--check` diz se a preparação ainda está em dia, e `--help` lista as opções.
2. **Abra a sessão** — com `claude`, ou qualquer wrapper que repasse os argumentos do claude:
   ```bash
   claude --name meuproduto-orchestrator
   ```
3. **Confira:** `/hefesto:hef.orchestrate` — ele mostra a preparação e cria o quadro se não houver um.
4. **Entregue algo:** `/hefesto:hef.ship "exportar pedidos em CSV"` (ou `/hefesto:hef.ship ABC-12` para um item que
   já está no quadro). Uma feature passa por um brainstorm com você, vira uma RFC e é planejada em segundo plano; o
   plano chega para você num formulário (`"plan_review": "human"`, que a configuração de quadro criada pelo hefesto
   define); ela é construída, conferida por outra sessão, e o pull request é acompanhado até a CI ficar verde. Uma
   correção de bug vai direto para a builder.
5. **Faça o merge** do pull request no GitHub com **Create a merge commit** e rode `/hefesto:hef.orchestrate` uma
   vez: ele registra o merge.

**O condutor da sessão única.** Numa sessão só, as etapas de plan e build rodam por um script, `hooks/lane-driver.sh`.
A passada da orchestrator o inicia em segundo plano (`lane-driver.sh run`); você também pode rodá-lo num terminal, na
pasta principal do projeto: `bash ~/.claude-framework/hooks/lane-driver.sh run` (`--once` para uma passada só,
`--interval <s>` para a espera entre passadas, padrão 60, `--dry-run` para ver o que ele lançaria). Ele planeja,
constrói, verifica e devolve ao builder um verify reprovado sozinho, e para quando não resta nada a fazer sem você.
Ele nunca faz merge e nunca responde por você. Ao parar, imprime uma linha por item: `⏸ <id> · <o que espera>`,
`▷ <id> · awaiting deploy (PR <url>)`, `✖ <id> · exit <código> — <primeira linha de erro>`, ou `idle`. O código de
saída diz por que ele parou:
- **0** — acabou o trabalho: a orchestrator pergunta a você o que as linhas `⏸` esperam e o inicia de novo.
- **1** — um erro, ou só restam itens que falharam (`✖`): leia a mensagem; ele não é reiniciado.
- **75** — outro condutor já roda para este projeto: nada foi feito.
O deploy continua com a orchestrator, uma passada do babysitter por passada da orchestrator. Para parar o condutor,
pare o processo dele (Ctrl-C no terminal); as execuções que ele lançou continuam, e o próximo condutor retoma pelo
ledger. Num host sem `systemd-run` e sem `setsid` (o macOS de fábrica) as execuções ficam presas ao condutor: pará-lo
para todas elas, cada uma registrando exit 143 e liberando seu claim, e o próximo condutor as lança de novo.

**Pausar o quadro.** Para cortar uma versão, fazer uma atualização ou ter uma hora de silêncio, peça à orchestrator uma
pausa: nenhum plan, build, verify ou deploy começa em item nenhum, e o que está rodando termina e é registrado. Ela roda
o comando; você também pode, num terminal na pasta principal do projeto, com o motivo num arquivo:
```bash
~/.claude-framework/hooks/ledger.sh pause --reason-file motivo.txt --until 2027-01-04T09:00Z --reviewed-by-human --by <seu nome>
~/.claude-framework/hooks/ledger.sh resume --reviewed-by-human --by <seu nome>
```
`--until` é opcional: nessa hora (UTC) a pausa termina sozinha. `ledger.sh paused` mostra a pausa em vigor, e todo resumo
começa por ela. O condutor continua esperando enquanto houver um item que ele poderia lançar, e o lança depois do `resume`.

## 6. Quatro sessões

1. **Prepare o projeto uma vez** — num terminal, na pasta principal do projeto:
   ```bash
   bash ~/.claude-framework/hooks/hefesto-setup.sh --lanes
   ```
2. **Abra e dê nome às quatro sessões**, cada uma no seu terminal, todas com o mesmo perfil do Claude Code. Os nomes
   vêm da pasta do projeto, ou de `"lane_prefix": "meuproduto"` em `orchestrate` no `.claude/project-status.json`:
   ```bash
   claude --name meuproduto-orchestrator
   claude --name meuproduto-planner
   claude --name meuproduto-builder
   claude --name meuproduto-deployer
   ```
   Um mapa explícito também serve: `"lanes": {"orchestrator": "…", "plan": "…", "build": ["…", "…"], "deploy": "…"}`.
   Rode a preparação de novo depois de mudar os nomes. Com um quadro externo que alimenta vários repositórios,
   `build` pode ligar cada builder aos seus repositórios, `"build": {"meuproduto-builder": ["app"], "meuproduto-ops": ["ops"]}`:
   cada builder recebe só os itens dos seus repositórios (um repositório fora de toda lista vai para todos). Rode a
   preparação de novo depois de editar as listas também — as sessões leem a cópia que a preparação fixou. A linha
   `owner: <builder>` de um item o manda para aquele builder, e uma linha `priority: P1` (ou `P1` no título) o
   classifica: o `next` entrega primeiro os itens que você fixou (`ledger.sh prioritize`), depois por prioridade,
   depois pela posição no quadro. É roteamento, não imposição: decide o que cada sessão recebe.
3. **Inicie cada sessão de etapa uma vez:** `/hefesto:hef.orchestrate --stage plan` na planner, `--stage build` na
   builder, `--stage deploy` na deployer. Daí em diante elas esperam a campainha da orchestrator, e cada uma
   narra a sua execução enquanto ela acontece (`· /hefesto:hef.spec`, `· write …/plan.md`, `· run: go test ./...`,
   `■ done`). As três etapas andam juntas; para mais builders, `"max_builders": 2` em `orchestrate` e abra
   também a `meuproduto-builder2`.
   **Sessões que fazem o trabalho elas mesmas:** acrescente `"lane_mode": "interactive"` em `orchestrate`, ou por
   etapa (`{"build": "interactive"}`). Cada sessão de etapa passa a planejar, construir ou publicar na própria
   conversa, no worktree do item, sem sessão em segundo plano e sem gasto além do da própria sessão. Dá para conversar
   com ela no meio da tarefa, e depois de compactar ou reiniciar ela retoma o que tem nas mãos. Abra essas sessões
   com `--permission-mode acceptEdits`, para que as edições no worktree não peçam permissão; a orchestrator fica no
   modo padrão.
4. **Na orchestrator:** `/hefesto:hef.orchestrate` — ele confere a preparação e encontra as três sessões.
5. **Mande as RFCs:** `/hefesto:hef.ship ABC-12` para um item com a sua RFC no quadro (`rfc: docs/rfcs/ABC-12.md`
   abaixo do título), ou `/hefesto:hef.ship "<ideia>"`. A orchestrator chama a planner; quando um plano fica pronto
   ela pede a sua aprovação, depois chama a builder, depois a deployer. Aprovações, respostas e pedidos de
   mudança acontecem todos na orchestrator; o merge você faz no GitHub.

As sessões de etapa compilam e testam por meio do `hooks/lane-build.sh <comando>` (por exemplo
`lane-build.sh go test ./...`): ele dá ao build um cache gravável próprio dentro do sandbox. Um build rodado sem ele
falha no cache somente-leitura.

**Quantas execuções ao mesmo tempo.** Uma execução lançada (uma sessão de plan, build, verify ou deploy em segundo
plano) roda destacada no seu próprio scope (`systemd-run --user --scope`) ou sessão (`setsid`), e por isso sobrevive à
orchestrator: fechar aquela sessão, ou o systemd-oomd matá-la, não para nenhum worker, e a próxima passada lê o
resultado de cada execução no ledger. Para parar uma execução, `kill <owner.pid>` com o pid de `ledger.sh show <id>`;
ela para o seu worker e registra a saída 143. Duas chaves em `orchestrate` evitam que as execuções sufoquem a máquina:
- `"max_concurrent_runs": 2` — execuções lançadas ao mesmo tempo, somando todos os repositórios e papéis do ledger
  (1–8, padrão 2). O trabalho interativo de uma sessão de etapa não é uma execução e não conta.
- `"min_free_mb": 4096` — um lançamento é recusado enquanto houver menos memória disponível que isso (`MemAvailable`,
  em MiB; 0 desliga), e enquanto a pressão de memória passar de 50 %.

Um lançamento recusado por qualquer das duas sai com **75**: ocupado, nada reivindicado nem registrado, tentado de
novo na próxima passada. Um verificador recusado assim é lançado de novo quando o seu build já esperou 10 minutos na
fase `verify` sem dono (numa sessão só, o condutor tenta de novo na passada seguinte).

**Rodar os testes do projeto antes do verificador** (opcional, desligado por padrão). Mais duas chaves em
`orchestrate`:
- `"tests": "make check"` — uma linha, o seu comando de testes. Todo verify em segundo plano o roda primeiro, na
  worktree do item (ou na pasta do app dele); uma suíte vermelha ou que estourou o tempo é um verify reprovado, que
  volta ao builder com o fim da saída, e nenhuma sessão de verificador é gasta com ele. O comando vem da configuração
  do quadro na sua pasta principal, nunca do branch. Num projeto configurado com `hefesto-setup.sh`, o setup registra o
  comando que viu, e o lançamento de uma sessão roda só esse: depois de definir ou mudar `tests`, rode
  `hefesto-setup.sh` de novo para aceitá-lo (uma sessão no sandbox consegue editar a configuração do quadro, então até
  lá o lançamento do verify dela é recusado, dizendo isso).
- `"tests_timeout_min": 30` — quanto tempo a suíte pode rodar (1–240 minutos, padrão 30).

Saiba o que você aceita ao definir `tests`: a suíte roda **fora do sandbox dos workers, como o seu usuário**, sobre
código que um worker de build escreveu. Esse código passa a alcançar o que você alcança — os arquivos do ledger do
hefesto, as suas credenciais —, então naquele projeto o sandbox dos workers deixa de limitar o builder. Qualquer sessão
que consiga chamar o launcher a roda. Defina só onde você rodaria os testes daquele branch no seu próprio terminal de
qualquer jeito. Enquanto a suíte roda, o verify dela ocupa uma das vagas de `max_concurrent_runs`, por até
`tests_timeout_min`: com o padrão de 2, uma suíte longa corta pela metade o que roda ao mesmo tempo.

## No dia a dia

- **Decisões** chegam como formulários na orchestrator. Responder um roda o comando certo, e o Claude
  Code mostra o pedido de permissão dele — confirme. Esse pedido é a sua assinatura; rode a orchestrator no
  modo de permissão padrão (num projeto de quatro sessões ela avisa nos modos auto, dontAsk ou bypassPermissions).
- **Quem decide.** Você decide quatro tipos; cada formulário diz qual no cabeçalho (`kind 1 · architecture/security`):
  **1** escolhas de arquitetura e segurança, **2** tipo e prioridade da tarefa, **3** promoções para uma branch de
  ambiente, **4** passos perigosos (irreversíveis, uma exclusão, qualquer coisa que o hefesto não consiga classificar).
  `orchestrate.autonomy.kinds_add` acrescenta tipos seus. Todo o resto a orchestrator decide sozinha e registra como
  `--by orchestrator`: registrar um merge, fixar de novo uma RFC, devolver um plano, fechar as próprias ops, responder
  as perguntas de um planner marcadas `{kind: none}` e aprovar uma ação de sessão feita só de leituras, testes ou
  dos comandos reversíveis e de canal que você autorizou. Os seus comandos levam `--reviewed-by-human --by <nome>`
  e o tipo (`--decision-kind <n>`). Encerrar ou reabrir um item é sempre seu: `drop`, `fold`,
  `supersede <id> --with <id2>` e `reopen`.
- **A autorização de autonomia.** A configuração sozinha não delega nada. A orchestrator mostra uma vez, num
  formulário de tipo 1, o que `ledger.sh autonomy preview` fixa: os hosts que uma leitura pode alcançar, os
  `read_paths` sob os quais um `cat` pode ler, os seus comandos `reversible` e `channels`, as listas fixas de leituras
  (logs, status, `curl -I`, `dig` …) e de testes, o modelo de branches de cada repositório e os comandos que você
  tirou do sandbox. **Turn on** é o seu `ledger.sh autonomy grant` (o diálogo dele); mudou qualquer um desses, a
  pergunta volta; `ledger.sh autonomy revoke` desliga, e todo passo volta a ser perguntado. Isso substitui as
  autorizações permanentes de leitura planejadas no HEF-28. Um comando numa ação delegada é exato e simples —
  espaços simples, sem aspas, sem `*`, sem `; | & $ < >` — ou é perguntado como tipo 4.
  **A proteção de branch é obrigatória para pushes delegados.** Proteja na forja as branches de integração, de
  ambiente e final (sem push direto): uma sessão pode mudar o estado git do repo depois que um push foi aprovado, e é
  a proteção da forja, não o `lane-guard.sh`, que mantém um push aprovado fora dessas branches.
- **RFCs** ficam em `docs/rfcs/<ID>.md`, uma por item, ligadas por uma linha `rfc:`. Se uma RFC muda depois
  que o plano foi aprovado, a builder para e a orchestrator pede que você alinhe o plano.
- **A linha de status** mantém a sua (perfil, modelo, pasta…) e acrescenta `ctx 45% · 90k/200k` (o contexto
  usado, os tokens no contexto sobre o tamanho da janela). As linhas das execuções em segundo plano
  (`▶ implement FAB-1 · 4m`) e das decisões que esperam por você (`⏸ FAB-3 · plan approval`) vêm desligadas;
  `"context": {"gauge_rows": true}` no `.claude/project-status.json` as mostra abaixo dela. Versione esse arquivo
  no git para as linhas aparecerem dentro de um worktree (`git add -f` quando os seus excludes globais ignoram
  `.claude/`). O resumo da passada da orchestrator lista execuções e
  decisões de qualquer jeito.
- **Compacte** quando a linha de status de uma sessão disser `/compact`, com o prompt próprio dela
  ([`performance.md`](performance.md), "Compact prompts per pane"). `/clear` só para trabalho sem relação.
  `context.compact_at` no `.claude/project-status.json` define quando ela avisa (40% por padrão; por sessão, ou 0
  para nunca).
- **Gasto e rede.** As execuções em segundo plano não têm limite de gasto a menos que você defina um: `orchestrate.usd_cap`
  limita cada execução, e `daily_usd_cap` o total de um quadro no dia; o trabalho feito numa sessão interativa não tem limite. Uma execução
  em segundo plano não acessa nenhum endereço da rede que não esteja listado: para trabalho com dependências,
  acrescente `"allowed_domains": ["registry.npmjs.org"]` em `orchestrate` (só nomes públicos).
- **Um GitHub Project como quadro.** As sessões podem tirar seus itens de um GitHub Project: cada issue do
  repositório que está no Project é um item (`BC-42` para a issue #42), e o Status dela é a coluna. O
  `/hefesto:hef.orchestrate` oferece os Projects do repositório quando você adota um quadro, e o `/hefesto:hef.ship`
  adiciona issues a ele; com `"publish": true` em `orchestrate`, cada mudança de estado move o cartão. Issues de
  contas de fora do time esperam você lê-las primeiro. Preparação e escopos: [`install.md`](install.md) §7, passo 14.
- **Vários apps num repositório** (`spec_roots`): o `/hefesto:hef.ship` pergunta qual app é dono de um item novo, e a
  orchestrator pergunta por todo item que não diz; cada item é planejado e construído na pasta do seu app.
  [`install.md`](install.md) §7, passo 15.
- **Se algo parecer errado**, rode `/hefesto:hef.doctor`, copie a mensagem exata e mande para o seu líder.

**Só em projetos de quatro sessões** — isto é feito por uma sessão de etapa:

- **Ações das sessões.** Qualquer coisa que uma sessão deva fazer por você (fazer o merge do PR #726 no SHA certo,
  cortar uma release, publicar em stg, rodar um backfill, reiniciar um container) é um formulário na orchestrator.
  Peça à orchestrator com as suas palavras. Ela escreve os passos, os heads exatos, as verificações de parada e os
  comandos, e mostra tudo. Você responde **Approve** e confirma o pedido de permissão. A sessão faz exatamente isso,
  sem nenhum pedido na tela dela, e avisa quando terminou ou onde parou. Um head que mudou, ou qualquer coisa fora do
  combinado, volta para você como um novo formulário. Com `context.gauge_rows: true`, a linha de status mostra cada
  uma que espera por você (`⏸ DET-7-A2 · action: merge PR #726`).
- **Receitas de deploy.** Escreva um deploy uma vez, por ambiente, em `orchestrate.deploy.recipes` no
  `.claude/project-status.json`: passos em ordem, cada um com um título e os seus comandos, com `{version}`, `{sha}` e
  `{env}` preenchidos quando você pede. Um passo com `"expect": "{version}"` para a execução quando a versão que ele
  lê de volta é outra.
  ```json
  "deploy": { "recipes": { "stg": { "steps": [
    { "title": "deploy",  "commands": ["/usr/bin/ssh deploy@stg-host ./deploy.sh {version}"] },
    { "title": "version", "commands": ["/usr/bin/curl -fsS https://stg-host/api/version/"], "expect": "{version}" } ] } } }
  ```
  Um comando que sai do sandbox (ssh, docker, um host interno) é acrescentado uma vez com
  `hefesto-setup.sh --lanes --unsandboxed-command "/usr/bin/ssh deploy@stg-host"` (um caminho absoluto); acrescente a
  checagem com curl do mesmo jeito quando `stg-host` for interno. Depois diga "deploy stg 1.4.2" na orchestrator: ela
  mostra um formulário com todos os comandos escritos, você aprova, e a deployer roda exatamente esses, passo a passo,
  sem nenhum pedido na tela dela. Mudar a receita depois não muda nada que já foi aprovado.
- **Trens de release.** Para promover vários repositórios juntos (um quadro externo com um mapa `repos`, e um modelo
  `branches` em cada repositório), nomeie-os em `orchestrate.deploy.trains`
  (`"app": {"repos": ["api", "ui"], "order": ["api", "ui"]}`), abra um PR de promoção por repositório contra a branch
  do ambiente, e peça à orchestrator "promote app to stg". É um formulário só; a deployer vai repositório por
  repositório nessa ordem — o estado do PR, as verificações, depois o merge — e uma falha num repositório para tudo
  antes do próximo.
- **Merges pela deployer.** Com `"merge_by": "lane"` em `orchestrate`, o formulário de merge ganha **Merge**: a
  deployer relê o PR (limpo, CI verde, head ainda o SHA que você viu), roda as suas `orchestrate.merge.checks` (por
  exemplo `changelog-check.sh -C {repo_path} placement --base origin/{base}`, por caminho absoluto) e faz o merge
  com um merge commit exatamente nesse head e o registra. `{repo_path}` é uma worktree temporária do PR nesse head,
  não o seu clone compartilhado, então toda verificação de merge da lane precisa nomear `{repo_path}` (uma que não
  nomeia é recusada quando o merge é rascunhado). Um head que mudou ou uma verificação vermelha voltam para
  você como um formulário; um conflito volta para a builder (abaixo). Um merge por repositório de cada vez. O padrão,
  `"merge_by": "person"`, não muda: o merge você faz no GitHub. Nos dois casos, todo PR esperando por você vem num
  **único** formulário de merge por passada: marque os que vão para o merge (até 16, os mais antigos primeiro); o
  resto espera a próxima passada.
- **Um PR atrás da base faz o merge forward sozinho.** Quando a babysitter vê um PR `behind` ou em `conflict` com a
  base, o item volta para o estágio de build (`ledger.sh forward`): a builder faz o merge da base na mesma branch
  (nunca um rebase, nunca um force push), mantém os dois lados de um conflito mecânico, roda os testes, faz o push, e
  a verifier confere o novo head antes do formulário de merge. Um conflito dos dois lados ou uma suíte vermelha é
  abortado e chega a você como uma pergunta com os dois trechos ou a saída da falha. Depois de três merges forward no
  mesmo PR, a orchestrator pergunta a você: **Merge forward** de novo ou **Later**.
- **Um FAIL do verify volta sozinho para a builder.** O item volta para o estágio de build (`ledger.sh rework`) com
  um brief de rework com hash, com as evidências dos gates que falharam; a builder corrige na mesma branch, faz o push
  no mesmo PR, e a verifier confere o novo head. São até `orchestrate.verify_rounds` rodadas (padrão 3; `0` = todo
  FAIL para em você, como antes). Passado o limite, um único bloqueio `verdict` cujas pendências o
  `ledger.sh questions <id>` mostra, e a orchestrator pergunta: **Another round**, **Re-verify** (o mesmo head) ou
  **Later**. Uma pendência que a builder contesta, ou cuja correção mudaria a spec, chega a você como uma pergunta; a
  sua resposta é a decisão, entregue às próximas execuções de rework e de verify. Um verify que recebeu uma decisão
  sua nunca faz o merge sozinho com `merge_by: auto`.
- **Merges sem formulário.** Com `"merge_by": "auto"`, um PR para a **branch de integração** entra sozinho quando os
  gates (verify, review, quality, scan) passaram no head que está aberto, o CI está verde e cada comando de
  `orchestrate.merge.checks` sai com 0. A configuração sozinha nunca liga isso: a orchestrator mostra uma vez o que
  fica fixado — por repositório o caminho, o `origin` e a branch de integração, e as verificações literais — e
  **Turn on** é o seu `ledger.sh merge-auto grant` (o diálogo de permissão dele). Mudou qualquer um desses, a
  pergunta volta. Um ambiente, `main`/`master` ou uma branch protegida nunca entram sozinhos (sem bloco `branches`
  a branch de integração é a `main`, então o auto nunca se aplica); num board que alimenta vários repositórios a
  autorização cobre os elegíveis, e o preview lista os outros como merge seu, com o motivo — os PRs deles chegam a
  você no formulário de merge. Um head que mudou, um gate que não passou ou
  uma verificação que falhou voltam para você no formulário de merge. Uma verificação de merge é dividida nos
  espaços e roda sem shell. Para desligar: `ledger.sh merge-auto revoke`.
- **O seu nome, uma vez.** O setup grava `"decider"` em `orchestrate` a partir de `git config user.name` quando ele
  não existe (nunca por cima do seu); a orchestrator registra as suas decisões com ele e para de perguntar o nome.

**Segurança num parágrafo.** As sessões mantêm o sandbox do Claude Code, e os comandos dentro dele rodam sem
perguntar. Fora dele rodam só os ajudantes do próprio hefesto, o `gh` e os comandos que você acrescentou com
`--unsandboxed-command`, cada um chamado como um comando simples; num projeto de quatro sessões esses comandos
acrescentados rodam só como uma ação aprovada. Com `"merge_by": "auto"`, as verificações de merge que você
autorizou também rodam fora dele, numa worktree do head fixado do PR — então leem os arquivos do próprio PR (um
`npm test` simples roda os scripts do PR), e o programa delas é um nome simples ou um caminho
absoluto na pasta de hooks do hefesto ou numa pasta bin do sistema (`/usr/bin` …) — um `./script` ou qualquer
outro arquivo que uma sessão poderia editar é recusado. Uma autorização dada antes de as verificações rodarem na
worktree do PR deixa de valer: assine-a mais uma vez. Uma verificação de merge da lane cujo programa você acrescentou
com `--unsandboxed-command` também lê a árvore do PR fora do sandbox. O ledger, as suas aprovações e o registro de qual sessão é qual ficam
em `~/.cache/hefesto`, onde nenhum comando com sandbox e nenhuma edição de arquivo chega. Os comandos que registram as
suas decisões rodam só na orchestrator, atrás de um pedido de permissão, e um `gh pr merge` nunca roda sem uma ação
aprovada ou sem o seu pedido. Uma sessão lê textos de itens e RFCs escritos por outras pessoas, então leia cada
formulário e cada pedido antes de responder.

## Notas de atualização

Rode o comando de instalação, depois a preparação em cada projeto (seção 2). Além disso:

- **Depois da 11.0 (next-priority, HEF-40):** rode `hefesto-setup.sh --lanes` de novo em todo projeto com sessões —
  até lá as sessões builder param com uma mensagem que cita esse comando (`hefesto-setup.sh --check` avisa). Um item
  cuja linha `priority:` não seja `P0`–`P9` (`priority: high`) passa a ser recusado no registro até você editar a linha.

- **Depois da 9.6.1 (quem decide, HEF-61):** rode o setup de novo em cada projeto e reabra as lanes: ele libera a
  forma `--by orchestrator` da orchestrator e pergunta só pela sua. Até você assinar a autorização de autonomia, toda
  decisão é perguntada como antes. Um comando que você digita diz quem decide: `supersede <id> --with <id2>` (o alvo
  saiu de `--by`), e `drop`, `fold`, `supersede` e `reopen` pedem `--reviewed-by-human --by <nome>`.
- **Para a 9.4:** rode o setup de novo em cada projeto e reabra as lanes: ele remove as perguntas de permissão das
  mecânicas do ledger, então um diálogo só aparece onde você assina. O gasto fica aberto a menos que
  `orchestrate.usd_cap` ou `orchestrate.daily_usd_cap` esteja definido: apague-os para não ter limite. O rodapé
  mostra só o medidor de contexto (`"context": {"gauge_rows": true}` traz as linhas de execução de volta).
- **Para a 9.3:** os comandos são escritos `/hefesto:hef.<nome>` em todo lugar, do jeito que o Claude Code os
  resolve (o nome sem o prefixo nunca funcionou para um plugin). Um repositório agora pode ter vários apps, cada um
  com a sua `.specify/` (`spec_roots`, [`install.md`](install.md) §7, passo 15); um repositório sem isso funciona como
  antes. Num repositório de um app só, um comando de spec rodado numa subpasta agora usa a `.specify/` do topo em vez
  de criar uma ali.
- **Para a 9.2:** rode a preparação com `--lanes` de novo e reinicie as sessões: ela cria o cache de build das
  sessões, e as sessões de etapa compilam por meio do `hooks/lane-build.sh`. Os hooks de um worker lançado não rodam
  mais o código do projeto fora do sandbox. Um GitHub Project pode ser o quadro.
- **Para a 9.1, num projeto de quatro sessões:** uma sessão agora roda um comando que sai do sandbox só como uma ação
  aprovada — todo comando da lista `--unsandboxed-command` da preparação e qualquer `excludedCommands` nas suas outras
  configurações do Claude Code. O `gh` (as leituras continuam livres) e os ajudantes do próprio hefesto não mudam. Se
  uma sessão usava um desses comandos sozinha na 9.0, agora ele é negado com uma mensagem que diz qual: peça uma ação
  à orchestrator (uma receita transforma uma ação repetida num formulário só).
