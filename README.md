# mcp-infra

Conjunto de MCP servers de rede/SOC publicados atrás de um **gateway MCP**
([ContextForge](https://github.com/IBM/mcp-context-forge), Apache 2.0).

```
Cliente (Claude Code / IDE / agente SOC)
     │  http://127.0.0.1:4444/servers/<id>/mcp   (JWT por usuário)
     ▼
 mcpgateway ──► zabbix-mcp   :8080/mcp  ──► Zabbix API
   (RBAC,   ──► wazuh-mcp    :3000/mcp  ──► Wazuh Manager
   auditoria,──► rancher-mcp  :8080/mcp  ──► Rancher / Steve
   rate limit)──► glpi-mcp    :8080/mcp  ──► GLPI (chamados, inventário)
            ──► netbox-mcp  :8000/mcp  ──► NetBox (DCIM/IPAM)
            ──► openvas-mcp :8000/mcp  ──► gateway REST ──► gvmd (OpenVAS)
            ──► huawei-<svc>:8080/mcp  ──► Huawei Cloud (9 serviços)
```

Os MCP servers **não publicam porta no host** — vivem só na rede
`mcp-internal`. As credenciais de Zabbix/Wazuh/Rancher/GLPI/NetBox ficam em
cada
server; o gateway conhece apenas identidade de usuário. Se o endpoint do
gateway vazar, o raio de alcance continua limitado ao que o perfil daquele
usuário expõe.

## Upstreams

Este repositório contém **apenas a camada de infraestrutura** do mcp-infra: a
configuração do gateway ContextForge, os manifestos k8s, o `docker-compose`, os
scripts de bootstrap/credenciais e a allowlist de ferramentas. Os MCP servers em
si são projetos de terceiros, **não versionados aqui** — cada um é clone de um
repositório público, e o que este repo guarda são os `000*.patch` com as
modificações aplicadas sobre eles.

Projetos usados, com os commits em que esta infra foi validada:

| Componente | Upstream | Licença | Commit | Patch local |
|---|---|---|---|---|
| Gateway MCP | [IBM/mcp-context-forge](https://github.com/IBM/mcp-context-forge) | Apache-2.0 | imagem `v1.0.8` | — |
| Zabbix | [initMAX/zabbix-mcp-server](https://github.com/initMAX/zabbix-mcp-server) | **AGPL-3.0** | `c3b93d5` (main) | — |
| Wazuh | [gensecaihq/Wazuh-MCP-Server](https://github.com/gensecaihq/Wazuh-MCP-Server) | MIT | `2ce080a` | `0001`, `0002` |
| Rancher | [mrostamii/rancher-mcp-server](https://github.com/mrostamii/rancher-mcp-server) | Apache-2.0 | `a2ccf84` (main) | — |
| Huawei Cloud | [huaweicloud-samples/iaas-mcp-server](https://github.com/huaweicloud-samples/iaas-mcp-server) | Apache-2.0 | `034d0aa` | `0003` |
| NetBox | [netboxlabs/netbox-mcp-server](https://github.com/netboxlabs/netbox-mcp-server) | Apache-2.0 | imagem `1.5.0` | — |
| OpenVAS | [greenbone-hive/openvas-mcp](https://github.com/greenbone-hive/openvas-mcp) | **AGPL-3.0+** | imagem `v0.2.2` (clone opcional em `v0.2.2`) | — |
| RAGFlow | [infiniflow/ragflow](https://github.com/infiniflow/ragflow) | Apache-2.0 | `7cb4e30` (main) | — |

O GLPI MCP server (`glpi-mcp-server/`) é desenvolvido neste repositório e vai
versionado normalmente.

O **NetBox MCP também não é clonado**: a NetBox Labs publica imagem oficial
multi-arch no Docker Hub a cada release, assinada com cosign e com SLSA
provenance. Não passa pelo `build-push.sh` (só pela lista de `--mirror`, caso os
nós não alcancem o Docker Hub) e não precisou de patch: ao contrário de Wazuh e
Huawei, já traz bearer próprio (`MCP_AUTH_TOKEN`) e é read-only por construção —
não há tool de escrita no código, nada a destravar.

O **OpenVAS MCP** trocou de projeto em dezembro de 2026: saiu o clone do
`CyberSecAuto-Labs/OpenVAS-MCP` (Python, falava GMP direto na 9390) e entrou
`greenbone-hive/openvas-mcp` (Rust, binário `gvm-mcp`), consumido como imagem —
`ghcr.io/greenbone-hive/openvas-mcp`, amd64/arm64, com SBOM CycloneDX e
procedência Sigstore. O upstream publica **só tag de release imutável — não
existe `latest`**, e por isso a tag espelhada no Harbor é a mesma do upstream. A
troca muda a arquitetura, não só a imagem: veja
[OpenVAS: o gateway REST é pré-requisito](#openvas-o-gateway-rest-é-pré-requisito).

> **`greenbone-hive` não é a organização verificada da Greenbone.** A verificada
> é [`greenbone`](https://github.com/greenbone) (desde 2017, 74 repos). A
> `greenbone-hive` foi criada em março de 2026, não é verificada e não publica
> site nem descrição. O que sustenta a afiliação é concreto:
> `greenbone-hive/rust-gvm-api` **redireciona** para `greenbone/rust-gvm-api`, e
> o GitHub só cria esse redirecionamento quando o repositório é transferido
> entre esses donos — o README do repo oficial ainda carrega os badges da URL
> antiga. Ou seja: org de incubação cujos projetos migram para a org oficial. O
> MCP ainda não migrou, e o README oficial do gateway lista "MCP" como
> *planned*. Trate como terceiro afiliado, não como fornecimento oficial.

O ContextForge **não é clonado** — roda como imagem (`ghcr.io/ibm/mcp-context-forge`),
e toda a configuração dele está versionada aqui: serviço no [docker-compose.yml](docker-compose.yml),
manifesto em [k8s/20-gateway.yaml](k8s/20-gateway.yaml) e as variáveis no `.env.example`.

> O cliente Zabbix é AGPL-3.0, e o OpenVAS MCP do greenbone-hive é AGPL-3.0+. Como
> os dois rodam sem modificações — um como clone, o outro como imagem do upstream —
> e não são redistribuídos dentro deste repo, a atribuição acima aponta para o
> fonte original; se vocês passarem a modificá-los, a obrigação de publicar o
> fonte da versão em rede recai sobre esse fork.

### Recriar os clones

Depois de clonar este repo, antes do `build-push.sh`:

```bash
git clone https://github.com/initMAX/zabbix-mcp-server.git
git clone https://github.com/mrostamii/rancher-mcp-server.git
git clone https://github.com/infiniflow/ragflow.git
```

O do OpenVAS é **opcional** — a stack roda com a imagem pronta. Ele serve para
construir a imagem a partir do código do release enquanto o pacote do GHCR não
for público, e para ler os docs da versão em produção. Por isso fica preso na
tag, não em `main` (que já está à frente: 197 tools e contrato 0.8.0 do
gateway):

```bash
git clone https://github.com/greenbone-hive/openvas-mcp.git openvas-mcp-server
git -C openvas-mcp-server checkout v0.2.2
```

Os dois que precisam de patch:

```bash
git clone https://github.com/gensecaihq/Wazuh-MCP-Server.git
git -C Wazuh-MCP-Server am ../0001-*.patch ../0002-*.patch
```

```bash
git clone https://github.com/huaweicloud-samples/iaas-mcp-server.git huawei-mcp-server
git -C huawei-mcp-server apply ../0003-*.patch
```

O `build-push.sh` verifica se os patches estão aplicados e avisa antes de
construir, então um clone sem patch não passa silenciosamente.

## Subir

```bash
cp .env.example .env
```

Gere os segredos e cole no `.env`:

```bash
for v in JWT_SECRET_KEY AUTH_ENCRYPTION_SECRET POSTGRES_PASSWORD ZABBIX_MCP_TOKEN WAZUH_AUTH_SECRET_KEY WAZUH_MCP_API_KEY GLPI_MCP_TOKEN; do echo "$v=$(openssl rand -hex 32)"; done
```

Preencha também `WAZUH_*`, `RANCHER_MCP_*`, `GLPI_*` e `PLATFORM_ADMIN_PASSWORD`.
As credenciais do Zabbix ficam em `zabbix-mcp-server/config.toml`
(seção `[zabbix.production]`) — o `ZABBIX_MCP_TOKEN` do `.env` é só o bearer
entre gateway e zabbix-mcp.

```bash
docker compose up -d --build
```

```bash
./bootstrap.sh
```

O `bootstrap.sh` registra os servers no gateway, espera a descoberta de tools
e cria dois **virtual servers**:

| Perfil    | Conteúdo                                                    |
|-----------|-------------------------------------------------------------|
| `soc-n1`  | só tools de leitura (alertas, eventos, hosts, chamados)     |
| `soc-ops` | todas as tools, incluindo ações                             |

A separação é feita por [classify-tools.py](classify-tools.py) e materializada
em **`soc-n1.allowlist`** — uma linha por tool. Na primeira execução o script
grava um rascunho heurístico; a partir daí **o arquivo é a autoridade**, não a
heurística. Revise, edite, rode `./bootstrap.sh` de novo.

A heurística classifica por segmento do nome, cobrindo as convenções em uso
(`host_create` do Zabbix, `harvester_vm_action` do Rancher, `get_wazuh_alerts`
do Wazuh, `BatchStopServers` da Huawei), verbos colados ao objeto
(`usermacro_createglobal`, `token_generate`)
e executores genéricos de duas fases (`action_prepare`/`action_confirm`, que
sozinhos executam qualquer escrita). Como segundo sinal, independente do nome,
ela também marca tools cuja **descrição** sugere efeito colateral — essas o
bootstrap lista na tela para você auditar, sem excluir automaticamente.

Modificadores antes do verbo (`Batch`, `Nova`, `Bulk`) são descartados antes da
análise — sem isso `BatchStopServers` esconde o `stop` no meio e passa por
leitura. Verbo de leitura na frente (`Show`, `List`, `Get`) encerra a questão,
mesmo que o último segmento pareça escrita: em `NovaShowServerAction` o
"action" é o objeto consultado.

Para conferir que uma mudança no vocabulário não reabriu um buraco antigo:

```bash
./classify-tools.py --self-test
```

Para apagar e regerar o rascunho do zero: `rm soc-n1.allowlist && ./bootstrap.sh`.

### GLPI: qual API e o que fica exposto

O [glpi-mcp-server](glpi-mcp-server/README.md) é o único server desta stack
escrito aqui. Ele fala com as duas gerações da API do GLPI, e a escolha é sua:

```ini
GLPI_API_FLAVOR=10        # /apirest.php   — App-Token + User-Token
GLPI_API_FLAVOR=11        # /api.php/v2    — OAuth2 client
GLPI_API_FLAVOR=auto      # deduz pela credencial preenchida
```

Em `auto` com credencial das duas, ele recusa o boot em vez de escolher por
conta própria — falar com a API errada em silêncio seria pior que não subir.

`GLPI_MCP_READ_ONLY=true` é o padrão e é mais forte que uma recusa em runtime:
as tools de escrita **não são registradas**, então o gateway não as descobre e
elas não podem entrar em nenhum perfil por um deslize na allowlist. Abrir a
trava expõe atualização e encerramento de chamado ao `soc-ops`; remoção de
item pede ainda `GLPI_MCP_ALLOW_DELETE=true`.

Com uma exceção nomeada:

```ini
GLPI_MCP_ALLOW_TICKET_CREATE=true   # abrir chamado continua valendo em read-only
```

Abrir chamado a partir de um alerta é triagem, não operação, e é a escrita de
menor risco que existe: **cria registro novo, não altera nem apaga nada**. Por
isso ela é uma exceção com nome próprio em vez de motivo para desligar o
read-only inteiro — `ticket_update`, `ticket_solution_add`, `ticket_assign` e
`item_delete` seguem indisponíveis. O rótulo da operação é conferido também no
cliente HTTP: uma escrita que não se identifique não passa, mesmo que alguém
registre a tool por engano.

Como `ticket_create` termina em verbo de escrita, a heurística do
`classify-tools.py` continua marcando-a como escrita — ela está na
`soc-n1.allowlist` por decisão explícita, e o `bootstrap.sh` a lista a cada
execução no aviso *"tools na allowlist que parecem ESCRITA — audite"*. O aviso
é o ponto: a exceção fica visível toda vez.

Os nomes de campo do GLPI variam por itemtype, por idioma da instalação e por
plugin. Em vez de embutir um mapa que envelhece, o server expõe
`glpi-field-catalog-list` — o agente descobre os campos e monta o filtro.

### Huawei Cloud: 9 serviços, uma imagem

O [huawei-mcp-server](huawei-mcp-server/README-mcp-infra.md) é o clone do
projeto de samples da Huawei com cinco correções nossas — inclusive a de um
`cce.json` com vírgula sobrando, que era a única spec inválida das 174 e
impedia o serviço de Kubernetes de subir.

O upstream publica um servidor por produto. Empacotamos **uma imagem só**:
`HUAWEI_MCP_SERVICE` escolhe qual sobe, e os specs de todos viajam juntos.
Trocar de serviço é mudar variável, não reconstruir.

| Serviço | Tools de leitura | | Serviço | Tools de leitura |
|---|---|---|---|---|
| `ecs` computação | 43 | | `cce` Kubernetes | 69 |
| `vpc` rede | 64 | | `elb` balanceador | 51 |
| `ces` métricas | 28 | | `lts` logs | 26 |
| `eip` IP elástico | 24 | | `swr` registry | 23 |
| `evs` disco | 14 | | **total** | **342** |

`HUAWEI_MCP_READ_ONLY=true` é o padrão, e aqui a trava é **determinística**:
cada operação do OpenAPI declara o verbo HTTP em `x-method`, e o que não for
GET/HEAD não vira tool. Nenhuma heurística de nome no caminho — a diferença
entre `ListCloudServers` e `BatchStopServers` é produção de pé ou no chão.

O `project_id` é obrigatório em 76% das operações e o agente não tem como
adivinhá-lo — ele é por conta e por região. O
[set-huawei-credentials.sh](set-huawei-credentials.sh) descobre e grava:

```bash
./set-huawei-credentials.sh
```

Ele pede AK/SK sem ecoar, sobe um container descartável, consulta o IAM de
verdade e só escreve no `.env` se a credencial for aceita — junto com o
`project_id` da região.

Isso **não substitui a política do IAM**. A trava esconde as tools; ela não
impede que o AK/SK escreva por outro caminho. Use um usuário IAM só de leitura.

As descrições das tools vêm em chinês — é como o upstream publica. O modelo
lida bem; quem auditar a lista no gateway é que vai ler chinês.

### Allowlist com glob

Com a Huawei são 342 tools a mais. Listar uma a uma seria uma revisão que
ninguém faz de verdade, então uma linha da allowlist agora pode ser um padrão:

```
huawei-ecs-*        # glob: alcança só o que a heurística já vê como leitura
glpi-ticket-create  # nome exato: decisão humana, vale contra a heurística
```

A diferença entre as duas formas é a trava. O **nome exato** é decisão humana e
vale mesmo se a heurística discordar — é assim que a abertura de chamado entra
no perfil de triagem. O **glob** é conveniência, e só alcança o que a heurística
já considera leitura. Sem essa assimetria, um `huawei-*` viraria porta aberta no
dia em que alguém trocasse `HUAWEI_MCP_READ_ONLY` para false.

Para curar de verdade, troque o glob pelos nomes que interessam.

### OpenVAS: o gateway REST é pré-requisito

O `docker run` do README do upstream parece um container solto, mas não é. O
server da Greenbone **não fala GMP** — ele fala só com o
[rust-gvm-api](https://github.com/greenbone/rust-gvm-api) **v0.5.0**, um
gateway REST que se põe na frente do `gvmd`:

```
openvas-mcp  ──HTTP /api/v1──►  rust-gvm-api  ──GMP via SOCKET UNIX──►  gvmd  ──►  scanner
  (aqui, no cluster)            (JUNTO do gvmd, fora da stack)
```

O elo da direita é **socket Unix**, não TCP: o gateway precisa enxergar
`/run/gvmd/gvmd.sock`. Por isso ele roda na máquina do GVM, não aqui — não dá
para pôr o gateway no cluster e apontá-lo para um gvmd remoto.

Nem o gateway REST nem o `gvmd` fazem parte desta stack. Sem o gateway o
container **sobe normalmente** e toda tool responde erro de conexão — é o modo
de falha a reconhecer. Aponte para a instalação existente:

```ini
OPENVAS_GVM_GATEWAY_URL=http://host.docker.internal:8080   # sem /api/v1
OPENVAS_GVM_USERNAME=observer
OPENVAS_GVM_PASSWORD=
```

Comece por `openvas_test_connection`: ela confere liveness e readiness do
gateway, a versão do `gvmd` e qual identidade chegou.

> O `GVM_ALLOW_INSECURE_GATEWAY=true` que aparece no README do upstream **não
> existe na v0.2.2** — é do `main`, ainda sem release. Na v0.2.2 um gateway em
> http simples fora do loopback é aceito sem flag nenhuma; a variável, se
> definida, é ignorada.

#### Subir o gateway junto do gvmd

**Pareamento de versão, não é opcional:** `openvas-mcp v0.2.2` ⇄ `rust-gvm-api
v0.5.0`. A v0.2.2 chama rotas sob `/api/v1` e foi verificada contra gvmd 26.43.0
/ GMP 22.8. O gateway 0.8.x moveu a superfície pública para `/gvm/public/v1` —
com ele toda tool responde 404. Quem quiser o 0.8.x precisa esperar o próximo
release do MCP (no `main` a migração já está feita).

O gateway oficial vive em `greenbone/rust-gvm-api`, na organização **verificada**
— e, como ele não publica imagem em registry público, o release traz `.deb`,
pacote Arch e um arquivo OCI:

```bash
gh release download v0.5.0 --repo greenbone/rust-gvm-api --pattern 'gvm-gateway_0.5.0-1_amd64.deb*' && sha256sum -c gvm-gateway_0.5.0-1_amd64.deb.sha256
```

Instalado na máquina do GVM, ele precisa de três coisas:

```ini
GVM_GATEWAY_GVMD_ENDPOINT=unix:///run/gvmd/gvmd.sock
GVM_GATEWAY_TRANSPORT_SECURITY_MODE=terminated_by_proxy
# listener padrão: 0.0.0.0:8080
```

O `TRANSPORT_SECURITY_MODE` é **obrigatório** e tem três valores: `disabled`,
`terminated_by_proxy` (TLS num proxy na frente) e `native` (TLS no próprio
gateway, com `GVM_GATEWAY_TLS_CERTIFICATE_PATH` e
`GVM_GATEWAY_TLS_PRIVATE_KEY_PATH`). Como o tráfego vai atravessar a rede até o
cluster, use `native` ou ponha um proxy TLS — `disabled` só para teste local.

Quem preferir container usa o arquivo OCI do mesmo release
(`gvm-gateway-0.5.0.oci.tar`), montando `/run/gvmd` de dentro do host:

```bash
skopeo copy oci-archive:gvm-gateway-0.5.0.oci.tar docker-daemon:gvm-gateway:0.5.0
```

#### A imagem não é pública no GHCR

Caminho e tag no compose e no manifesto são os que o upstream documenta
(`ghcr.io/greenbone-hive/openvas-mcp:v0.2.2`, sem `latest`), e o caminho confere
com o que o `release.yml` do upstream publica — ele o deriva do próprio nome do
repositório (`ghcr.io/${GITHUB_REPOSITORY,,}`). Mesmo assim, **o pacote não é
público**, verificado em 2026-12-11 e de novo em 2026-12-14:

- anônimo: `UNAUTHORIZED: authentication required`
- autenticado com conta comum do GitHub: `DENIED: permission_denied: read_package` (HTTP 403)

A diferença entre as duas mensagens é a informação útil — o GHCR usa a primeira
tanto para pacote privado quanto inexistente, e só a segunda distingue. **Logar
no GHCR não resolve**: o pacote existe e contas de fora não têm acesso. Também
não adianta tentar release anterior: a permissão do GHCR é por *pacote*, não por
tag, então v0.2.1 e v0.2.0 estão atrás do mesmo 403 — e, pelas notas da v0.2.2,
a v0.2.0 nunca chegou a ser publicada e a v0.2.1 saiu sem assets. O caminho
pré-Greenbone que a v0.1.0 documentava (`ghcr.io/clawosiris/openvas-mcp-server`)
também não é público. Pacote novo no GHCR nasce privado; falta alguém da
organização virar a visibilidade.

O contorno que não depende disso está no
[build-openvas-image.sh](build-openvas-image.sh): ele baixa o **binário oficial
do release**, que é público, confere o SHA-256 e o empacota numa base
distroless. O binário amd64 é musl estático (`static-pie`, 11,5 MB), então não
compila Rust nenhum — a imagem sai com 22,4 MB e responde `gvm-mcp 0.2.2`:

```bash
./build-openvas-image.sh
```

```bash
./k8s/prepare.sh
```

O script confere o checksum antes de empacotar, roda `--version` na imagem antes
de publicar, e grava a linha `mirror:openvas-mcp:` no `images.lock` para o
`prepare.sh` refletir nos manifestos. Opções: `--no-push` (só constrói),
`--arch arm64`, `--from-source` (compila o crate do clone, demora bem mais) e
`--dry-run`. O `Dockerfile` que ele gera reproduz os defaults de ambiente da
imagem do upstream, com `USER` numérico para o `runAsNonRoot` do kubelet não
depender de resolver o nome `nonroot`.

A base `distroless/static-debian12:nonroot` traz 150 certificados em
`/etc/ssl/certs/ca-certificates.crt`, então gateway REST em HTTPS funciona. Para
nó arm64 o asset é `gvm-mcp-linux-arm64.tar.gz`, que é glibc — aí a base vira
`gcr.io/distroless/cc-debian12:nonroot`. Alternativa equivalente: construir do
`Dockerfile` do próprio clone (`openvas-mcp-server/`), que compila o crate em
Rust e demora bem mais.

A procedência Sigstore do arquivo se confere com `gh attestation verify
gvm-mcp-linux-amd64-musl.tar.gz --owner greenbone-hive` — num `gh` que tenha o
subcomando `attestation`; o desta máquina não tem, então essa verificação está
**pendente** (o SHA-256 confere).

#### Credencial nenhuma no container

Este é o único MCP da stack que não guarda credencial. O `Authorization` de
cada chamada é **repassado** ao gateway REST como identidade `gvmd`, e é assim
que cada chamador age como ele mesmo. A consequência prática: `GVM_USERNAME` e
`GVM_PASSWORD` **não** estão no serviço nem na Secret que o pod lê, porque ali
eles virariam *identidade fallback* — toda chamada anônima que alcançasse a
porta passaria a agir como aquele usuário do GVM.

A credencial de leitura vive num lugar só: o registro do backend no
ContextForge, com `auth_type=basic`. O `bootstrap.sh` e o `bootstrap.py` do
Job aprenderam esse modo (os outros backends usam `bearer` ou `none`), e no
k8s ela vem da Secret separada `mcp-openvas-caller-secrets`, que o Job lê e o
Deployment não.

`MCP_REQUIRE_CALLER_AUTH=true` completa o arranjo: chamada de tool sem
`Authorization` é recusada em vez de cair num fallback. A trava é **por tool
call** — `initialize` e `tools/list` continuam respondendo a quem alcançar a
porta. Quem fecha isso é a rede `mcp-internal` no compose e a NetworkPolicy
`role: mcp-backend` no k8s, como nos demais.

#### Somente leitura, por anotação

`GVM_READ_ONLY=true` é o padrão e a trava é **declarativa**: cada tool do
upstream carrega a anotação `read_only_hint`, e o que não a tem **não é
registrado**. Sobram ~90 das 174 tools do conjunto `default`. Como no
`glpi-mcp`, o que não é registrado o gateway não descobre — não entra em perfil
nenhum por deslize na allowlist. Não há heurística de nome no caminho.

Na `soc-n1.allowlist` isso é uma linha:

```
openvas-openvas-*     # slug do gateway + prefixo que o próprio server aplica
```

O nome dobrado é o mesmo caso de `netbox-netbox-*`. O glob só alcança o que a
heurística já considera leitura, então virar `OPENVAS_READ_ONLY=false` não abre
`start_task` nem `delete_target` para o perfil de triagem. Uma tool merece
atenção: `openvas_export_report` é anotada como leitura pelo upstream (e o glob
a inclui) mas **baixa o relatório** — abrindo sessão própria no gateway, com
teto de 3 MB. Se download não cabe na triagem, troque o glob pelos nomes que
interessam.

#### Ligar no ContextForge e conferir ponta a ponta

Na ordem — cada passo só faz sentido se o anterior passou.

**1. O gateway REST responde.** A rota `/api/v1/version` não pede
autenticação, então é o teste mais barato (e prova a versão do `gvmd`):

```bash
curl -fsS http://SEU-GVM:8080/api/v1/version
```

**2. A credencial de leitura vale no `gvmd`.** Quem autentica é o gateway,
abrindo sessão GMP:

```bash
curl -fsS -u observer -X POST http://SEU-GVM:8080/api/v1/session
```

**3. O server MCP está no ar.** `initialize` e `tools/list` ficam abertos de
propósito (é o que o ContextForge usa para descobrir as tools); só a chamada de
tool exige `Authorization`:

```bash
kubectl -n mcp-infra exec deploy/mcpgateway -- curl -fsS -X POST http://openvas-mcp:8000/mcp -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' -d '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}'
```

**4. Registrar no ContextForge.** O registro já está nos dois bootstraps, com
`auth_type=basic` lendo `OPENVAS_GVM_USERNAME`/`OPENVAS_GVM_PASSWORD` — sem as
duas variáveis ele **pula** o openvas e avisa. No compose:

```bash
./bootstrap.sh
```

No Kubernetes, os secrets primeiro e depois o Job:

```bash
./k8s/make-secrets.py && kubectl apply -f k8s/secrets.yaml && kubectl -n mcp-infra delete job mcp-bootstrap --ignore-not-found && kubectl apply -f k8s/50-bootstrap-job.yaml
```

```bash
kubectl -n mcp-infra logs job/mcp-bootstrap -f
```

**5. As tools entraram no perfil certo.** A classificação roda dentro do
próprio bootstrap (passo 5 dele), que imprime quantas tools vieram de cada
backend — procure a linha `openvas: N tools`. Federadas, elas ficam
`openvas-openvas-*`.

A linha `openvas-openvas-*` do [soc-n1.allowlist](soc-n1.allowlist) está
**comentada**: descomente depois de olhar a lista, e rode o bootstrap de novo —
o arquivo manda sobre a heurística. Lembrando que glob só alcança o que a
heurística já considera leitura; nome exato é override humano.

Com `GVM_READ_ONLY=true` o próprio server já não registra tool de escrita, e o
que não é registrado o gateway não descobre. A allowlist é a segunda tranca, não
a primeira.

#### Vindo do server antigo

Até dezembro de 2026 este lugar era do `CyberSecAuto-Labs/OpenVAS-MCP`, que
falava GMP na 9390 e trazia autorização própria por chave (`MCP_API_KEYS` +
`MCP_POLICY_FILE`). Ele saiu inteiro. O que ficou obsoleto:

- a entrada dele no `build-push.sh` — a imagem agora é de terceiro, espelhável
  com `./build-push.sh --mirror-only openvas-mcp`. O diretório `openvas-mcp-server/`
  continua existindo, mas é **outro projeto**: em 14/12/2026 ele passou a ser o
  clone de `greenbone-hive/openvas-mcp` na tag `v0.2.2`, e é opcional;
- o ConfigMap `openvas-mcp-policy` do `36-mcp-openvas.yaml` (reescrito);
- no `.env`: `OPENVAS_GVM_HOST`, `OPENVAS_GVM_PORT`, `OPENVAS_GVM_TLS`,
  `OPENVAS_GVM_TLS_NO_VERIFY`, `OPENVAS_MCP_KEY` e `OPENVAS_MCP_API_KEYS` não
  são mais lidos por nada. `OPENVAS_GVM_USERNAME` e `OPENVAS_GVM_PASSWORD`
  continuam valendo, com o mesmo significado.

### Token do Wazuh expira em 24h

O wazuh-mcp não aceita a API key direto no `Authorization`: ela é trocada em
`/auth/token` por um JWT de 24h, e é esse JWT que o gateway guarda. Agende a
renovação, senão o Wazuh some do gateway depois de um dia:

```bash
(crontab -l 2>/dev/null; echo "0 */12 * * * /home/marcelo/mcp-infra/refresh-wazuh-token.sh >> /tmp/mcp-infra-refresh.log 2>&1") | crontab -
```

### Senha do admin

O ContextForge exige, para conta privilegiada: **mínimo 22 caracteres**, com
maiúscula, minúscula e caractere especial, sem padrões comuns ou sequenciais e
sem derivar do e-mail. O `.env` só semeia o admin no primeiro boot — depois
disso a troca é pela UI, e ela é obrigatória no primeiro login.

## Conectar um cliente

```bash
export MCP_TOKEN=$(docker compose exec -T mcpgateway python3 -m mcpgateway.utils.create_jwt_token -u "$PLATFORM_ADMIN_EMAIL" -e 10080 | tail -n1)
```

```bash
claude mcp add -t http soc-n1 http://127.0.0.1:4444/servers/<ID>/mcp -H "Authorization: Bearer $MCP_TOKEN"
```

O `bootstrap.sh` imprime os IDs no final.

## Antes de expor para o time

- `SECURE_COOKIES=true` e um terminador TLS na frente do `:4444`.
- `GATEWAY_BIND=0.0.0.0` só depois do TLS estar no lugar.
- Trocar o JWT compartilhado por SSO (`EMAIL_AUTH_ENABLED` já está ligado;
  o ContextForge suporta Entra ID, Keycloak, Okta, OIDC genérico).
- Ligar OTel no serviço `mcpgateway` (bloco comentado no compose) para ter
  trilha de auditoria de cada tool call fora do container.
- `RANCHER_MCP_READ_ONLY=true` e `GLPI_MCP_READ_ONLY=true` já são o default
  aqui. Só mude com intenção.
