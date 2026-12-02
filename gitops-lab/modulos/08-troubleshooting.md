# Módulo 8 — Troubleshooting

**Regra geral:** de fora para dentro. Argo CD → Kubernetes → Pod → Aplicação.

```bash
bash scripts/status.sh                                   # visão geral
argocd app get <app>                                     # o que o Argo CD acha
kubectl -n <ns> get pods                                 # o que o Kubernetes acha
kubectl -n <ns> describe pod <pod>                       # eventos (final da saída)
kubectl -n <ns> logs <pod> --previous                    # logs do container que morreu
kubectl get events -A --sort-by=.lastTimestamp | tail -20
```

## Problemas comuns

| Sintoma | Causa provável | O que fazer |
|---|---|---|
| Application `Unknown` / `ComparisonError` com "repository not found" | Repositório privado ou URL errada | Confira `repoURL`; repositório público ou `argocd repo add` |
| Application `OutOfSync` e não sincroniza | Erro no YAML ou no template | `argocd app get <app>` mostra a mensagem; rode `helm template` / `kubectl kustomize` localmente |
| Mudança no Git não aparece | Esqueceu o push, ou Argo CD ainda não consultou (até 60 s) | `git log origin/main -1`; `argocd app get <app> --refresh` |
| Pod `ImagePullBackOff` | Imagem ou tag não existe, ou sem internet | `describe pod` → Events |
| Pod `CrashLoopBackOff` | A aplicação inicia e morre | `logs --previous` |
| Pod `Pending` | Sem CPU/memória no nó | `describe pod` → "Insufficient memory"; feche apps ou pare algo |
| Pod `OOMKilled` | Passou do limite de memória | Aumente `resources.limits.memory` no Git |
| `keda-demo` com erro "no matches for kind ScaledObject" | KEDA ainda instalando | Aguarde: a Application tem `retry` configurado |
| `http://*.localhost:8080` não abre | Cluster parado ou Traefik não pronto | `k3d cluster list`; `kubectl -n kube-system get pods` |
| Argo CD lento ou travando | Pouca memória livre | `free -h`; feche abas; `k3d cluster stop/start` |
| `permission denied ... docker.sock` | Usuário fora do grupo docker | `sudo usermod -aG docker $USER` e novo login |
| `bash: $'\r': command not found` | Script salvo com final de linha do Windows | `sed -i 's/\r$//' scripts/*.sh` (o `.gitattributes` previne) |

## Rede corporativa: proxy, DNS e inspeção TLS

Em casa, o lab só precisa de internet. Na rede de uma empresa, três coisas costumam quebrar a subida, nesta ordem:

| Sintoma | Causa | Como confirmar |
|---|---|---|
| Pods do `kube-system` presos em `ContainerCreating`; evento `lookup registry-1.docker.io: Try again` | **Proxy obrigatório.** O Docker do notebook usa o proxy, mas o containerd dentro do nó k3d não herda | `env \| grep -i proxy` no notebook; `kubectl -n kube-system describe pod <pod>` |
| Proxy configurado no nó, mas `lookup proxy.empresa...: SERVFAIL` | **DNS interno.** O nome do proxy só resolve no DNS do notebook, não dentro dos containers | `getent hosts <proxy>` (funciona) x `docker run --rm busybox nslookup <proxy>` (falha) |
| `ImagePullBackOff` com `x509: certificate signed by unknown authority` (ex.: `quay.io`, `ghcr.io`) | **Inspeção TLS.** O proxy abre o HTTPS e reassina com a CA da empresa | `openssl s_client -proxy <proxy>:<porta> -connect quay.io:443 \| grep issuer` mostra a CA da empresa |
| Argo CD: `x509: certificate signed by unknown authority` ao baixar um chart | Mesma inspeção TLS, agora no **repo-server** do Argo CD | `kubectl -n argocd get applications` → mensagem em `ComparisonError` |

**Os scripts 01 e 02 já resolvem os quatro sozinhos** (veja `scripts/lib-rede.sh`):

- leem `HTTPS_PROXY` do notebook, trocam o nome do proxy pelo **IP** e repassam ao nó do cluster e aos pods do Argo CD;
- montam no nó os `.crt` de `/usr/local/share/ca-certificates` (onde a TI instala a CA da empresa);
- cadastram a CA no Argo CD **só** para os hosts que de fato passam por inspeção. Para um host com CA própria, o Argo CD deixa de usar as CAs públicas, então cadastrar em todos quebraria o resto.

Ajustes manuais, se precisar:

```bash
LAB_PROXY=http://10.0.0.1:3128 bash scripts/01-criar-cluster.sh   # força outro proxy
LAB_PROXY=nenhum               bash scripts/01-criar-cluster.sh   # ignora o proxy do ambiente
LAB_CA_CERT=~/ca-empresa.crt   bash scripts/01-criar-cluster.sh   # CA fora do caminho padrão
```

> Proxy e CA entram no nó **na criação** do cluster. Se você mudou de rede (casa ↔ empresa), recrie: `bash scripts/destruir-lab.sh` e depois 01 → 02 → 03. É GitOps: nada se perde.

**SSH não passa pelo proxy HTTP.** O Argo CD só fala SSH via proxy SOCKS5. Atrás de um proxy HTTP, use `repoURL: https://...`. Para repositório privado, use um token só-leitura (`argocd repo add https://... --username x --password <token>`), não uma deploy key.

## Exercício final: quebre e conserte

Peça a alguém (ou faça você mesmo, sem olhar) uma destas mudanças no Git e descubra o problema só com os comandos acima:

1. `image.tag: "6.99.99"` em `values-dev.yaml`
2. `resources.limits.memory: 5Mi` em `values-prd.yaml`
3. `targetPort: errado` no `kustomize/web-app/base/service.yaml`
4. Um erro de indentação em `charts/web-app/templates/service.yaml`

Para cada um, anote: sintoma, comando que revelou a causa, correção. É exatamente o raciocínio de um plantão SRE.
