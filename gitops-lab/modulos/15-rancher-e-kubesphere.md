# Módulo 15 — Plataformas de gestão: Rancher e KubeSphere

**Objetivo:** entender o que uma "plataforma de gestão de Kubernetes" acrescenta ao cluster puro, subir o **Rancher** no notebook e importar o cluster do lab, e saber onde o **KubeSphere** se encaixa.

## O problema que elas resolvem

Um cluster é fácil de criar. Difícil é cuidar de **dezenas** de clusters (DEV, HML, PRD, um por cliente, nuvens diferentes): quem acessa o quê, atualizações, monitoramento, catálogo de apps, backup. As plataformas dão **uma console só** para isso. Analogia: o **vCenter** para vários ESXi.

| | Rancher (SUSE) | KubeSphere | OpenShift (Red Hat) | NKP (Nutanix) |
|---|---|---|---|---|
| Ideia | Gerenciar **qualquer** cluster (EKS, AKS, GKE, k3s, RKE2, on-prem) de um lugar | "Container platform" completa por cima de um cluster, com foco em desenvolvedores | Kubernetes corporativo completo, com suporte | Gestão de frota + pacote Day 2 sobre Nutanix e nuvens |
| Instala | Num cluster de gestão (ou um container, em lab) | Dentro do próprio cluster (Helm) | É a própria distribuição | Cluster de gestão com Cluster API |
| Pontos fortes | Multi-cluster, RBAC centralizado, Fleet (GitOps), catálogo Helm, provisiona RKE2/k3s | Multi-tenancy por workspace, DevOps (pipelines), observabilidade e app store na UI | Segurança forte por padrão (SCC), Routes, operadores, suporte | Integração com o storage e a infra Nutanix |
| Licença | Open source (Apache 2.0); suporte pago SUSE | Confira a edição: a distribuição open source mudou em 2025 | Comercial (OKD é a versão comunitária) | Comercial |
| Analogia | vCenter para vários clusters | Um "portal self-service" no cluster | Um vSphere "fechado" com tudo incluído | vCenter + Prism |

O **Freelens** (módulo 1) é um cliente desktop: vê e mexe nos clusters do seu `kubeconfig`. O Rancher é um **servidor**: muitas pessoas, com login (pode ser Keycloak/Entra ID, módulo 13), RBAC e auditoria, num lugar só.

## Rancher na prática

Em laboratório, o Rancher roda num único container (em produção ele vai num cluster RKE2/k3s com 3 nós e alta disponibilidade). Usa cerca de 1,5 GB.

```bash
docker run -d --name rancher --restart=unless-stopped --privileged \
  -p 9080:80 -p 9443:443 -e CATTLE_BOOTSTRAP_PASSWORD=Lab-Rancher-123 \
  rancher/rancher:v2.16.0

docker logs -f rancher 2>&1 | grep -m1 "Bootstrap Password"   # ou use a senha acima
```

1. Abra https://localhost:9443 (certificado autoassinado: aceite o aviso), entre com `admin` / `Lab-Rancher-123` e defina uma senha nova.
2. **Server URL:** o Rancher pergunta o endereço que os clusters vão usar para falar com ele. O cluster k3d roda em containers, então use o IP do WSL/Ubuntu: `hostname -I | awk '{print $1}'` → `https://<esse-ip>:9443`.
3. **Importar o cluster do lab:** *Cluster Management* → *Import Existing* → *Generic* → nome `gitops-lab` → copie o comando `kubectl apply -f https://...` mostrado (o segundo, com `--insecure`/`curl -k`, por causa do certificado autoassinado) e rode com o contexto `k3d-gitops-lab`.
4. Em 1-2 minutos o cluster fica **Active**. Explore: workloads, namespaces, eventos, *Apps* (catálogo Helm) e o **Fleet** (*Continuous Delivery*), que é o GitOps nativo do Rancher.

```bash
kubectl -n cattle-system get pods      # o agente que o Rancher instalou no seu cluster
kubectl -n cattle-system logs deploy/cattle-cluster-agent --tail=5   # procure "Connected to proxy"
```

### Na rede da empresa (proxy e inspeção TLS)

- Se o seu shell tem `HTTPS_PROXY`, o `curl` do comando de importação tenta passar pelo proxy para chegar ao IP do WSL e falha calado (`error: no objects passed to apply`). Rode com `curl --noproxy '*' --insecure -sfL ...` ou exporte `NO_PROXY` com o IP.
- O Rancher baixa da internet os *system charts* (agente, Fleet). Atrás de proxy com inspeção TLS ele precisa do proxy **e** da CA da empresa, senão o cluster fica em **Waiting for API to be available** e o log mostra `Failed to find system chart`. Suba o container assim:

```bash
docker run -d --name rancher --restart=unless-stopped --privileged -p 9080:80 -p 9443:443 \
  -e CATTLE_BOOTSTRAP_PASSWORD=Lab-Rancher-123 \
  -e HTTPS_PROXY="$HTTPS_PROXY" -e HTTP_PROXY="$HTTPS_PROXY" \
  -e NO_PROXY=localhost,127.0.0.1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,.svc,.cluster.local \
  -v /etc/ssl/certs/ca-certificates.crt:/tmp/ca-bundle.crt:ro \
  -e SSL_CERT_FILE=/tmp/ca-bundle.crt -e GIT_SSL_CAINFO=/tmp/ca-bundle.crt \
  rancher/rancher:v2.16.0
```

> **Validação (02/12/2026), atrás do proxy corporativo:** o Rancher v2.16.0 subiu (~1,1 GB), o login pela API funcionou, o manifesto de importação foi aplicado e o agente conectou (`Connected to proxy`). Com a CA da empresa o erro de *system charts* sumiu, mas o cluster ficou em *Waiting for API to be available* (o Rancher não alcançou a API do cluster pelo túnel). Numa rede sem inspeção TLS esse passo costuma fechar sozinho em 1-2 minutos; se travar, veja `docker logs rancher | grep -i error`.

### Exercícios

1. Crie um usuário `n1` no Rancher (*Users & Authentication*) com o papel **Read-Only** só no projeto do namespace `web-helm-dev`. Entre com ele e tente apagar um pod.
2. Compare o **Fleet** com o Argo CD (módulo 2): os dois leem o Git e aplicam no cluster. Quando cada um faz sentido? (Dica: Fleet nasceu para milhares de clusters de borda; Argo CD tem a melhor UI de diff e sync.)
3. Configure o login do Rancher com o Keycloak do módulo 13 (*Users & Authentication* → *Keycloak (OIDC)*).

Para remover: no Rancher, *Delete* do cluster importado (remove o `cattle-system`), depois `docker rm -f rancher`.

## KubeSphere

O KubeSphere instala **dentro** do cluster (via Helm, chart `ks-core`) e entrega uma console com **workspaces** (multi-tenancy: cada time/cliente no seu espaço), DevOps (pipelines baseados em Jenkins), monitoramento, logs e uma loja de apps. Na versão 4, as funções viram **extensões** instaladas sob demanda.

No notebook de 8 GB ele não cabe junto com o resto do lab (pede algo como 2 CPUs e 4 GB só para ele, mais as extensões). Para estudar:

1. Leia a documentação oficial (kubesphere.io) e **confira a edição e a licença atuais** antes de propor a um cliente: a distribuição da edição open source mudou em 2025.
2. Se tiver uma VM com 16 GB, crie um k3d só para ele e instale o `ks-core` pelo Helm, seguindo o guia da versão.
3. Compare com o Rancher pela pergunta que o cliente faz: "preciso gerenciar **muitos clusters**" (Rancher) ou "preciso de um **portal self-service** para os times dentro do cluster" (KubeSphere, OpenShift)?
