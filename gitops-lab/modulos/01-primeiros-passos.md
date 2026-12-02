# Módulo 1 — Primeiros passos no cluster

**Objetivo:** se localizar no Kubernetes usando o que você já sabe de VMware.

## Tradução VMware → Kubernetes

| VMware / infra | Kubernetes | Comando para ver |
|---|---|---|
| vCenter | API do Kubernetes (control plane) | `kubectl cluster-info` |
| Host ESXi | Node (nó) | `kubectl get nodes` |
| VM | Pod (um ou mais containers) | `kubectl get pods -A` |
| Pasta / Resource Pool | Namespace | `kubectl get namespaces` |
| Template + "manter N VMs ligadas" | Deployment | `kubectl get deploy -A` |
| VIP do load balancer | Service | `kubectl get svc -A` |
| Regra de publicação no proxy reverso | Ingress | `kubectl get ingress -A` |
| Console do vCenter | Freelens / Argo CD UI | — |

## Exercícios

**1. Olhe o cluster**

```bash
kubectl get nodes -o wide          # 1 nó: o container k3d-gitops-lab-server-0
docker ps                          # repare: o "servidor" é um container Docker
kubectl get namespaces             # argocd, keda, web-helm-dev, web-kustomize-prd...
kubectl get pods -A                # tudo que está rodando
```

**2. Investigue um pod**

```bash
kubectl -n web-helm-dev get pods
kubectl -n web-helm-dev describe pod <nome-do-pod>    # eventos no final: muito útil em troubleshooting
kubectl -n web-helm-dev logs deploy/web-helm-dev      # logs da aplicação
kubectl -n web-helm-dev exec -it deploy/web-helm-dev -- sh   # "entrar" no container (exit para sair)
```

**3. Teste o autorreparo do Kubernetes** (antes do GitOps!)

```bash
kubectl -n web-helm-prd get pods -w      # deixe rodando num terminal
# em outro terminal, apague um pod:
kubectl -n web-helm-prd delete pod <um-dos-pods>
```

O Deployment pede 2 réplicas. Um pod sumiu, então o Kubernetes cria outro em segundos. É parecido com o HA do vSphere, mas para cada aplicação.

**4. Abra o Freelens**

Abra o Freelens pelo menu do Ubuntu. Ele lê o `~/.kube/config` e mostra o cluster `k3d-gitops-lab`. Navegue em *Workloads → Pods* e *Network → Ingresses*. Tudo o que você fez no terminal aparece ali.

**5. Veja o consumo**

```bash
bash scripts/status.sh
kubectl top pods -A --sort-by=memory | head
```

## Para fixar

- O Kubernetes trabalha com **estado desejado**: você declara "quero 2 réplicas" e ele corre atrás.
- O GitOps (próximo módulo) leva essa ideia para o Git: o estado desejado fica **versionado**.
