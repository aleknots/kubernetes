# cicd-lab: passo a passo manual (sem os scripts)

Este guia sobe o mesmo laboratório do [README](README.md) **sem usar os scripts**, digitando cada comando e clicando em cada tela. O resultado final é igual ao dos scripts `01` a `06`, mas aqui você vê o que acontece por trás e aprende onde cada peça é configurada.

Use os scripts quando quiser rapidez; use este guia para aprender. Se travar em algum passo, o script correspondente na tabela abaixo mostra a versão automatizada do mesmo passo.

| Passo deste guia | O que você faz à mão | Script equivalente |
| :-: | :--- | :--- |
| 0 | Preparar o WSL2 e o `.env` | parte do `01-subir-stack.sh` |
| 1 | Subir PostgreSQL, Bitbucket, Bamboo, SonarQube e Nexus | `01-subir-stack.sh` |
| 2 | Criar o cluster k3d na rede `cicd-net` | `02-criar-cluster.sh` |
| 3 | Instalar o Argo CD com Helm | `03-instalar-argocd.sh` |
| 4 | Configurar o Docker Registry no Nexus pela interface | `04-configurar-nexus.sh` |
| 5 | Finalizar os wizards (Bitbucket, Bamboo, SonarQube) | não tem script: sempre manual |
| 6 | Criar o repositório no Bitbucket e enviar o código | `05-bootstrap-gitops.sh --init-repo` |
| 7 | Ligar o Argo CD ao Bitbucket e criar as Applications | `05-bootstrap-gitops.sh` |
| 8 | Rodar a esteira etapa por etapa (teste, Sonar, imagem, GitOps) | `06-simular-esteira.sh` |
| 9 | Promover para PRD com aprovação manual | `06-simular-esteira.sh <tag> --env prd` |
| 10 | Conferir e desligar o lab | `status.sh` e `destruir-lab.sh` |

---

## Passo 0: preparar o ambiente

Requisitos: os mesmos do README (WSL2 com 10 GB de RAM, `docker`, `docker compose`, `k3d`, `kubectl`, `helm`, `curl`, `git`).

**1. Entre na pasta do lab:**

```bash
cd "/mnt/c/Users/<voce>/GitHub/kubernetes/cicd-lab"
```

**2. Confira a memória do WSL2.** Abaixo de 8 GB, suba só os serviços de que precisar no momento (veja o passo 1):

```bash
free -h
```

**3. Crie o `.env`** a partir do exemplo. É dele que o Docker Compose lê portas, imagens, senhas e memória das JVMs:

```bash
ls -la            # o .env.example só aparece com -a
cp .env.example .env
```

> [!NOTE]
> No Linux, arquivos que começam com ponto (`.env.example`, `.env`, `.gitignore`) são **ocultos**: o `ls` simples não mostra. Use `ls -a` ou `ls -la` para vê-los.

Abra o `.env` e leia as variáveis. As senhas `admin123` e `*_lab_pass` são só para o lab local.

**4. Carregue o `.env` no terminal atual**, para usar `$NEXUS_ADMIN_PASSWORD`, `$BITBUCKET_USER` e as outras variáveis nos próximos comandos:

```bash
set -a; source .env; set +a
echo "$NEXUS_ADMIN_USER / $BITBUCKET_USER"
```

> Abriu outro terminal? Rode esse `source` de novo.

**5. Confira o `vm.max_map_count`.** O SonarQube usa um Elasticsearch interno que exige pelo menos `262144`; com menos, ele não sobe. Veja o valor atual:

```bash
sysctl vm.max_map_count
```

Se já for `262144` ou mais, não mexa: o Ubuntu recente já vem com `1048576`, e ajustar para `262144` só **diminuiria** o valor. Só se for menor, aumente:

```bash
[ "$(sysctl -n vm.max_map_count)" -ge 262144 ] || sudo sysctl -w vm.max_map_count=262144
```

O `sysctl -w` vale até o WSL reiniciar. Para deixar fixo, crie um arquivo em `/etc/sysctl.d/` (o `/etc/sysctl.conf` não é lido no boot em versões recentes do Ubuntu):

```bash
echo 'vm.max_map_count=262144' | sudo tee /etc/sysctl.d/99-sonarqube.conf
```

---

## Passo 1: subir os serviços com Docker Compose

Leia o `docker-compose.yml` antes de subir. Pontos para observar:

- Todos os serviços estão na rede `cicd-net`. Dentro dela, um container acha o outro pelo nome: `bitbucket`, `sonarqube`, `nexus`, `postgres`.
- Um único PostgreSQL atende Bitbucket, Bamboo e SonarQube. O arquivo `postgres/init-dbs.sql` cria os 3 bancos e usuários **só no primeiro boot** do volume.
- Os dados ficam em volumes Docker (`postgres_data`, `bitbucket_data`...), por isso sobrevivem a um `docker compose down`.
- O `bamboo-agent` está no *profile* `agent`: ele só sobe quando pedido, depois do wizard do Bamboo.

**1. Suba o PostgreSQL primeiro e confira os bancos:**

```bash
docker compose up -d postgres
docker compose ps postgres          # espere STATUS = healthy
docker exec -it cicd-postgres psql -U "$POSTGRES_ADMIN_USER" -c '\l'
```

Na lista devem aparecer `bitbucket`, `bamboo` e `sonarqube`.

**2. Suba os outros serviços, um de cada vez,** para acompanhar o boot de cada JVM (1 a 3 minutos cada):

```bash
docker compose up -d nexus
docker compose up -d sonarqube
docker compose up -d bitbucket
docker compose up -d bamboo
```

> Pouca RAM? Suba só o que vai usar agora. Para a esteira completa, você precisa de todos.

**3. Acompanhe até todos ficarem `healthy`:**

```bash
docker compose ps
docker compose logs -f sonarqube    # Ctrl+C para sair do log
docker stats --no-stream            # consumo de RAM de cada container
```

**4. Teste os endpoints de saúde,** os mesmos que o `healthcheck` do Compose usa:

```bash
curl -s http://localhost:7990/status                        # Bitbucket: {"state":"RUNNING"}
curl -s http://localhost:8085/rest/api/latest/status        # Bamboo
curl -s http://localhost:9000/api/system/status             # SonarQube: "status":"UP"
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8081/service/rest/v1/status   # Nexus: 200
```

---

## Passo 2: criar o cluster k3d

Leia o `cluster/k3d-cicd-lab.yaml`. Ele define o que torna a esteira possível:

| Trecho | Para quê |
| :--- | :--- |
| `network: cicd-net` | os nós do k3d entram na mesma rede dos containers: o Argo CD acessa `http://bitbucket:7990` e o containerd acessa `http://nexus:5000` |
| `kubeAPI.hostPort: "6551"` | API do Kubernetes em `127.0.0.1:6551` (não conflita com o `gitops-lab`) |
| `ports: 8090:80` e `8444:443` | o Traefik do k3s publica os Ingress em `http://*.localhost:8090` |
| `registries.config` | *mirror*: quando um pod pede `localhost:5000/demo-app`, o containerd baixa de `http://nexus:5000`. Sem isso, `localhost` dentro do nó seria o próprio nó, não o Nexus |

**1. Confirme que a rede `cicd-net` existe** (o passo 1 a criou):

```bash
docker network ls | grep cicd-net
```

**2. Crie o cluster:**

```bash
k3d cluster create --config cluster/k3d-cicd-lab.yaml
```

**3. Confira o cluster, o contexto e a rede:**

```bash
kubectl config current-context      # k3d-cicd-lab
kubectl get nodes -o wide
docker network inspect cicd-net --format '{{range .Containers}}{{.Name}} {{end}}'
```

A última linha deve listar os containers da esteira e também `k3d-cicd-lab-server-0` e `k3d-cicd-lab-serverlb`.

**4. Veja o mirror do registry dentro do nó** (é o `registries.yaml` gerado pelo k3d):

```bash
docker exec k3d-cicd-lab-server-0 cat /etc/rancher/k3s/registries.yaml
```

---

## Passo 3: instalar o Argo CD com Helm

Leia o `argocd/values-argocd-lab.yaml`: ele liga o Ingress em `argocd.localhost`, desliga TLS no `argocd-server` (o Traefik atende em HTTP), reduz a reconciliação para 30 s e limita a memória de cada componente.

**1. Adicione o repositório Helm do Argo:**

```bash
helm repo add argo https://argoproj.github.io/argo-helm
helm repo update argo
helm search repo argo/argo-cd       # versão do chart que será instalada
```

**2. Instale no namespace `argocd`:**

```bash
helm upgrade --install argocd argo/argo-cd \
  --namespace argocd --create-namespace \
  --values argocd/values-argocd-lab.yaml \
  --wait --timeout 5m
```

**3. Acompanhe os pods e o Ingress:**

```bash
kubectl -n argocd get pods
kubectl -n argocd rollout status deployment/argocd-server --timeout=180s
kubectl -n argocd get ingress
```

**4. Pegue a senha inicial do `admin`.** O Argo CD gera uma senha aleatória num Secret:

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
```

Abra <http://argocd.localhost:8090> e entre com `admin` e essa senha.

---

## Passo 4: configurar o Docker Registry no Nexus

O Nexus guarda as imagens da `demo-app`. São 4 ajustes; aqui eles são feitos pela interface (o script `04` faz os mesmos pela API REST).

**1. Pegue a senha inicial do `admin`.** O Nexus gera uma senha aleatória no primeiro boot:

```bash
docker exec cicd-nexus cat /nexus-data/admin.password; echo
```

**2. Primeiro login e troca de senha.** Abra <http://localhost:8081>, clique em **Sign in** e entre com `admin` e a senha acima. O assistente pede:

- **nova senha:** use a do `NEXUS_ADMIN_PASSWORD` do `.env` (padrão `admin123`);
- **acesso anônimo:** escolha **Enable anonymous access**. É o que permite ao k3d baixar imagens sem `imagePullSecret`.

**3. Ative o Docker Bearer Token Realm.** Sem ele, `docker login` no Nexus falha. Clique na engrenagem (**Administration**), depois em **Security → Realms**, mova **Docker Bearer Token Realm** para *Active* e clique em **Save**.

**4. Crie o repositório Docker.** Em **Repository → Repositories → Create repository**, escolha **docker (hosted)** e preencha:

| Campo | Valor |
| :--- | :--- |
| Name | `docker-local` |
| HTTP (Repository Connectors) | marque e use a porta `5000` |
| Allow anonymous docker pull | marque |
| Blob store | `default` |
| Deployment policy | `Allow redeploy` |

Clique em **Create repository**. A porta 5000 já está publicada no `docker-compose.yml`, por isso não precisa reiniciar nada.

**5. Teste o registry com uma imagem qualquer:**

```bash
echo "$NEXUS_ADMIN_PASSWORD" | docker login localhost:5000 -u "$NEXUS_ADMIN_USER" --password-stdin
docker pull busybox:latest
docker tag busybox:latest localhost:5000/teste/busybox:1
docker push localhost:5000/teste/busybox:1
curl -s -u "$NEXUS_ADMIN_USER:$NEXUS_ADMIN_PASSWORD" "http://localhost:8081/service/rest/v1/search?repository=docker-local" | grep '"name"'
```

A imagem também aparece em **Browse → docker-local**. O `docker push` para `localhost:5000` funciona sem HTTPS porque o Docker aceita `localhost` como registry inseguro por padrão.

> **Como o script faz o mesmo pela API:** `PUT /service/rest/v1/security/users/admin/change-password`, `PUT .../security/anonymous`, `PUT .../security/realms/active` e `POST .../repositories/docker/hosted`. Veja `scripts/04-configurar-nexus.sh`.

---

## Passo 5: wizards iniciais (Bitbucket, Bamboo e SonarQube)

Estes passos são manuais também no caminho com scripts. Siga a seção **"4. Finalizar os wizards iniciais"** do [README](README.md#4-finalizar-os-wizards-iniciais-1ª-execução), com estes complementos:

- **Bitbucket:** crie o usuário `admin` com a senha do `BITBUCKET_PASSWORD` do `.env`. Os próximos passos usam essa senha.
- **Bamboo:** depois do wizard, suba o agente. O `--build` constrói a imagem `bamboo-agent/Dockerfile`, com Docker CLI, Python, SonarScanner e `yq`:

  ```bash
  docker compose --profile agent up -d --build bamboo-agent
  docker compose logs -f bamboo-agent     # espere o agente registrar no servidor
  ```

  Depois aprove o agente em **Administration → Agents**, se pedido.
- **SonarQube:** depois de trocar a senha, gere o token em **My Account → Security → Generate Tokens** e grave no `.env`:

  ```bash
  sed -i 's|^SONAR_TOKEN=.*|SONAR_TOKEN=cole-o-token-aqui|' .env
  set -a; source .env; set +a
  ```

---

## Passo 6: criar o repositório no Bitbucket e enviar o código

O Bitbucket será a fonte da verdade da esteira: o código da app, os manifestos GitOps e o pipeline do Bamboo ficam num repositório só, `DEMO/demo-app`.

**1. Crie o projeto e o repositório pela interface.** Em <http://localhost:7990>:

1. **Projects → Create project**: nome `Demo CI/CD Lab`, chave `DEMO`.
2. Dentro do projeto, **Create repository**: nome `demo-app`, branch padrão `main`.

> **Pela API (o que o script faz):**
>
> ```bash
> curl -u "$BITBUCKET_USER:$BITBUCKET_PASSWORD" -H 'Content-Type: application/json' \
>   -d '{"key":"DEMO","name":"Demo CI/CD Lab"}' http://localhost:7990/rest/api/1.0/projects
> curl -u "$BITBUCKET_USER:$BITBUCKET_PASSWORD" -H 'Content-Type: application/json' \
>   -d '{"name":"demo-app","scmId":"git","defaultBranch":"main"}' http://localhost:7990/rest/api/1.0/projects/DEMO/repos
> ```

**2. Monte o repositório numa pasta de trabalho** com `app/`, `gitops/` e `bamboo-specs/`. Ela fica fora do repositório do curso, para não misturar os dois Gits:

```bash
mkdir -p ~/cicd-lab-work
cp -r app gitops bamboo-specs ~/cicd-lab-work/
cd ~/cicd-lab-work
git init -b main
git config user.name "Seu Nome"
git config user.email "voce@cicd-lab.local"
git add .
git commit -m "feat: commit inicial da demo-app, gitops e bamboo-specs"
```

**3. Envie para o Bitbucket.** O Git pede usuário e senha do Bitbucket:

```bash
git remote add origin http://localhost:7990/scm/demo/demo-app.git
git push -u origin main
```

> Para não digitar a senha a cada push: `git config credential.helper store` (grava a senha em texto puro em `~/.git-credentials`; aceitável só no lab).

Atualize a página do repositório no Bitbucket: as 3 pastas devem aparecer.

**Atenção às duas URLs do mesmo repositório:**

| Quem acessa | URL | Por quê |
| :--- | :--- | :--- |
| Você, no WSL2 | `http://localhost:7990/scm/demo/demo-app.git` | porta publicada no host |
| Argo CD e Bamboo, dentro da `cicd-net` | `http://bitbucket:7990/scm/demo/demo-app.git` | nome do container na rede Docker |

---

## Passo 7: ligar o Argo CD ao Bitbucket

**1. Cadastre o repositório no Argo CD.** O repositório é privado, então o Argo CD precisa de credencial. Pela interface (<http://argocd.localhost:8090>): **Settings → Repositories → Connect Repo**, e preencha:

| Campo | Valor |
| :--- | :--- |
| Connection method | `VIA HTTP/HTTPS` |
| Type | `git` |
| Project | `default` |
| Repository URL | `http://bitbucket:7990/scm/demo/demo-app.git` |
| Username / Password | os do Bitbucket (`.env`) |

Clique em **Connect**: o status deve ficar **Successful**.

> **Por baixo, o Argo CD guarda isso num Secret** com a label `argocd.argoproj.io/secret-type=repository`. É o que o script cria:
>
> ```bash
> kubectl -n argocd get secrets -l argocd.argoproj.io/secret-type=repository
> ```

**2. Crie o AppProject.** Ele limita de onde o Argo CD pode ler (`http://bitbucket:7990/*`) e para onde pode implantar (`demo-app-dev` e `demo-app-prd`):

```bash
cd "/mnt/c/Users/<voce>/GitHub/kubernetes/cicd-lab"
cat argocd/projeto-cicd-lab.yaml
kubectl apply -f argocd/projeto-cicd-lab.yaml
```

**3. Crie as duas Applications** e compare as `syncPolicy`:

```bash
diff argocd/app-demo-dev.yaml argocd/app-demo-prd.yaml
kubectl apply -f argocd/app-demo-dev.yaml
kubectl apply -f argocd/app-demo-prd.yaml
kubectl -n argocd get applications
```

| Application | Sync | Comportamento |
| :--- | :--- | :--- |
| `demo-app-dev` | `automated` com `prune` e `selfHeal` | aplica sozinho qualquer commit no `overlays/dev` e desfaz mudanças manuais no cluster |
| `demo-app-prd` | manual | fica **OutOfSync** até alguém clicar em **Sync**: é a "aprovação" de produção |

**4. O que esperar agora:** a `demo-app-dev` tenta subir a imagem `localhost:5000/demo-app:v1.0.0`, que ainda não existe no Nexus. Os pods ficam em `ImagePullBackOff` até o passo 8 publicar a imagem. Isso é esperado:

```bash
kubectl -n demo-app-dev get pods
```

---

## Passo 8: rodar a esteira etapa por etapa

Agora você faz à mão o que o Bamboo (ou o script `06`) faz a cada push: **testar → analisar → empacotar → publicar → atualizar o GitOps**. Defina a versão que vai sair:

```bash
cd ~/cicd-lab-work
export TAG=v1.0.1
```

### 8.1 Testes unitários com cobertura

Os testes rodam num container Python descartável, como num agente de CI limpo. O `coverage.xml` gerado é usado pelo SonarQube:

```bash
docker run --rm -v "$PWD/app:/work" -w /work python:3.12-slim \
  bash -lc "pip install --quiet -r requirements-dev.txt && pytest --cov=src --cov-report=xml:coverage.xml --cov-report=term-missing"
ls -l app/coverage.xml
```

Se algum teste falhar, a esteira **para aqui**: nada é publicado.

### 8.2 Análise no SonarQube

O scanner roda na rede `cicd-net` para alcançar `http://sonarqube:9000` e lê o `app/sonar-project.properties` (chave do projeto, pastas de código e testes, caminho do `coverage.xml`):

```bash
docker run --rm --network cicd-net -v "$PWD/app:/usr/src" \
  sonarsource/sonar-scanner-cli:latest \
  -Dsonar.host.url=http://sonarqube:9000 \
  -Dsonar.token="$SONAR_TOKEN" \
  -Dsonar.projectVersion="$TAG"
```

Abra <http://localhost:9000/dashboard?id=demo-app> e veja bugs, code smells, cobertura e o resultado do **Quality Gate**. Numa esteira real, um Quality Gate reprovado também pararia a esteira.

### 8.3 Build e push da imagem no Nexus

```bash
echo "$NEXUS_ADMIN_PASSWORD" | docker login localhost:5000 -u "$NEXUS_ADMIN_USER" --password-stdin
docker build --build-arg APP_VERSION="$TAG" --build-arg GIT_COMMIT="$(git rev-parse --short HEAD)" \
  -t "localhost:5000/demo-app:$TAG" ./app
docker push "localhost:5000/demo-app:$TAG"
```

Teste a imagem localmente antes de entregá-la ao cluster:

```bash
docker run --rm -d --name demo-teste -p 8000:8000 "localhost:5000/demo-app:$TAG"
sleep 3; curl -s http://localhost:8000/healthz; echo
docker rm -f demo-teste
```

Confira a tag no Nexus: **Browse → docker-local → demo-app**.

### 8.4 Atualizar o GitOps (deploy em DEV)

Na esteira GitOps, o CI **não** dá `kubectl apply`: ele só muda a tag da imagem no Git, e o Argo CD aplica. Edite a `newTag` do overlay de DEV:

```bash
sed -i -E "s|^([[:space:]]*newTag:[[:space:]]*).*|\1$TAG|" gitops/demo-app/overlays/dev/kustomization.yaml
git diff
```

Antes de enviar, veja exatamente o que o Argo CD vai aplicar (o `kubectl` já traz o Kustomize):

```bash
kubectl kustomize gitops/demo-app/overlays/dev | grep -E 'image:|host:|namespace:'
```

Envie o commit:

```bash
git add gitops/demo-app/overlays/dev/kustomization.yaml
git commit -m "chore(gitops): atualiza demo-app dev para $TAG"
git push
```

### 8.5 Ver o Argo CD sincronizar

Em até 30 s, o Argo CD detecta o commit e aplica. Acompanhe pela interface (app `demo-app-dev`) ou pelo terminal:

```bash
kubectl -n argocd get application demo-app-dev -w     # Ctrl+C quando ficar Synced / Healthy
kubectl -n demo-app-dev get pods,svc,ingress
kubectl -n demo-app-dev get deploy demo-app -o jsonpath='{.spec.template.spec.containers[0].image}'; echo
```

Abra <http://demo-app-dev.localhost:8090>: a aplicação responde com a versão `v1.0.1`.

**Teste o `selfHeal`:** mude algo direto no cluster e veja o Argo CD desfazer, porque o Git é a fonte da verdade:

```bash
kubectl -n demo-app-dev scale deploy demo-app --replicas=3
kubectl -n demo-app-dev get pods -w     # em alguns segundos volta para 1 réplica
```

---

## Passo 9: promover para PRD com aprovação manual

A promoção usa **a mesma imagem** já testada em DEV: nada é reconstruído, só a tag muda no overlay de PRD.

```bash
cd ~/cicd-lab-work
sed -i -E "s|^([[:space:]]*newTag:[[:space:]]*).*|\1$TAG|" gitops/demo-app/overlays/prd/kustomization.yaml
git add gitops/demo-app/overlays/prd/kustomization.yaml
git commit -m "chore(gitops): promove demo-app prd para $TAG"
git push
```

Agora a `demo-app-prd` fica **OutOfSync** e **não** é aplicada sozinha. Para "aprovar":

1. No Argo CD, abra `demo-app-prd` e clique em **App Diff**: é a revisão do que vai mudar em produção.
2. Clique em **Sync → Synchronize**.
3. Acompanhe os 2 pods subirem e abra <http://demo-app-prd.localhost:8090>.

> Pelo terminal, com a CLI `argocd` instalada: `argocd app sync demo-app-prd`.

---

## Passo 10: conferir e desligar

**Visão geral do lab:**

```bash
docker compose ps
docker stats --no-stream
k3d cluster list
kubectl -n argocd get applications
```

**Desligar sem perder dados** (wizards, licenças, repositórios e imagens ficam nos volumes):

```bash
k3d cluster delete cicd-lab
docker compose --profile agent down --remove-orphans
```

Para voltar depois: passo 1 (`docker compose up -d`), passo 2 (cluster), passo 3 (Argo CD) e passo 7 (repositório e Applications). Os wizards e o Nexus não precisam ser refeitos.

**Apagar tudo, inclusive os dados:**

```bash
k3d cluster delete cicd-lab
docker compose --profile agent down -v --remove-orphans
rm -rf ~/cicd-lab-work
```

Depois disso, o próximo boot volta do zero: senha inicial do Nexus, wizards e `init-dbs.sql` de novo.

---

## O que você praticou

| Conceito | Onde apareceu |
| :--- | :--- |
| Rede Docker compartilhada e DNS por nome de container | passos 1, 2 e 6 (`bitbucket:7990`, `nexus:5000`) |
| Mirror de registry no containerd | passo 2 (`registries.yaml`) |
| Instalação com Helm e `values` | passo 3 |
| Registry privado, realms e acesso anônimo | passo 4 |
| Esteira de CI: teste, qualidade, build, publicação | passos 8.1 a 8.3 |
| GitOps: o CI só altera o Git, o Argo CD aplica | passos 8.4 e 8.5 |
| `selfHeal`, sync automático e sync manual como aprovação | passos 7, 8.5 e 9 |
| Promoção da mesma imagem entre ambientes | passo 9 |

Com isso entendido, os scripts e a **Forma A** do README (Bamboo de verdade) passam a ser só a automação dos mesmos passos.
