# Módulo 7 — KEDA (e o que o Karpenter faz na AWS)

**Objetivo:** escalar uma aplicação por evento/horário, inclusive até zero.

## Quem escala o quê

| Ferramenta | Escala | Com base em | Roda neste lab? |
|---|---|---|---|
| HPA (nativo) | Pods | CPU/memória; mínimo 1 réplica | Sim (não usado) |
| **KEDA** | Pods | Eventos: fila, Kafka, cron, Prometheus...; **pode ir a zero** | **Sim** |
| **Karpenter** | Nós (máquinas EC2) | Pods que não cabem no cluster | Não: só AWS (EKS) |

Resumo: o KEDA decide **quantos pods**; o Karpenter decide **quantas máquinas** para rodá-los.

## O exemplo do lab

`keda-demo/` tem um Deployment **sem `replicas:`** e um `ScaledObject` com gatilho `cron`: 2 réplicas de segunda a sexta, das 08:00 às 18:00 (horário de Brasília); zero fora disso.

```bash
kubectl -n keda-demo get scaledobject
kubectl -n keda-demo get hpa                # o KEDA cria e gerencia um HPA por trás
kubectl -n keda-demo get pods
```

## Exercícios

**1. Faça o worker ligar daqui a pouco**

Veja a hora (`date`). Em `keda-demo/scaledobject.yaml`, ajuste a janela para começar daqui a 3 minutos e durar 5. Exemplo, se agora são 14:20:

```yaml
        start: 23 14 * * *
        end: 28 14 * * *
```

Push e acompanhe:

```bash
kubectl -n keda-demo get pods -w
```

Às 14:23 sobem 2 pods; às 14:28 (mais o `cooldownPeriod` de 60 s) eles vão a zero.

**2. Por que não tem `replicas:` no Deployment?**

Adicione `replicas: 1` em `keda-demo/deployment.yaml` e faça push. O Argo CD (selfHeal) força 1 e o KEDA força 0 ou 2: os dois brigam e a app fica alternando. Remova a linha. Regra: **quando existe autoscaler, o Git não define réplicas**. (Alternativa avançada: `ignoreDifferences` na Application.)

**3. Pense em casos reais**

- Fila de pedidos (SQS, RabbitMQ, Kafka): escala pelo tamanho da fila; zero pods quando a fila está vazia.
- Relatórios noturnos de um banco: sobem às 02:00, somem às 04:00.
- Ambientes de DEV desligados fora do horário comercial: economia direta na conta da nuvem.

## Karpenter em uma página

Num EKS (Kubernetes da AWS):

1. O KEDA (ou HPA) pede 20 pods.
2. Não há espaço nos nós atuais; os pods ficam `Pending`.
3. O Karpenter vê os pods pendentes, escolhe o tipo de EC2 mais barato que serve (inclusive Spot) e cria a máquina em segundos.
4. Quando a carga cai, ele consolida os pods em menos nós e desliga as EC2 sobrando.

Pense no DRS + DPM do vSphere, mas criando e destruindo servidores. Para estudar: [karpenter.sh](https://karpenter.sh) e o workshop [EKS Workshop](https://www.eksworkshop.com).
