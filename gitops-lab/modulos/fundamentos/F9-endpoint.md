# F9 — O que é "endpoint" (em DevOps e SRE)

**Objetivo:** entender os vários sentidos da palavra *endpoint*, que aparece em quase toda conversa de DevOps/SRE, e ver cada um funcionando no cluster.

Endpoint quer dizer **"o ponto final onde alguém atende"**: um endereço que recebe uma chamada. O que muda é **quem atende** e **em qual camada**.

## Os sentidos da palavra

| Contexto | O que é o endpoint | Exemplo | Analogia com infra |
|---|---|---|---|
| **API REST** | URL + método de uma operação | `GET https://api.empresa.com/v1/pedidos/42` | O ramal de um departamento |
| **Health check** | URL que diz se a app está viva/pronta | `/healthz`, `/readyz`, `/actuator/health` | O "ping" do monitoramento, só que da aplicação |
| **Métricas** | URL que o Prometheus lê | `/metrics` | O agente SNMP do servidor |
| **Kubernetes Service** | Lista de IP:porta dos pods prontos atrás do Service | `EndpointSlice` do Service `web-app` | Os membros de um pool do load balancer |
| **Load balancer / Ingress** | O endereço público que recebe o tráfego | `https://app.empresa.com` → ALB → pods | O VIP do F5 |
| **Nuvem (AWS/Azure)** | Endereço da API do serviço, ou acesso privado a ele | `s3.us-east-1.amazonaws.com`; **VPC Endpoint** / **Private Endpoint** | Um link privado até o serviço, sem passar pela internet |
| **Segurança** | O dispositivo do usuário | "EDR de endpoint" (Defender, CrowdStrike) | O antivírus do notebook |

Em SRE, **o endpoint é onde você mede**: o SLI de disponibilidade normalmente é "% de respostas 2xx/3xx do endpoint `/api/...`", e o *blackbox monitoring* chama o endpoint de fora, como um usuário.

## Na prática, no cluster do lab

Os comandos usam a app `web-helm-dev` (podinfo), que tem endpoints de saúde, métricas e API.

**1. Endpoints de saúde e de API (camada HTTP):**

```bash
curl -s http://helm-dev.localhost:8080/healthz        # {"status":"OK"}: o processo está vivo
curl -s http://helm-dev.localhost:8080/readyz         # pronto para receber tráfego?
curl -s http://helm-dev.localhost:8080/api/info | jq  # endpoint de API: versão, hostname do pod
curl -s http://helm-dev.localhost:8080/metrics | head # endpoint que o Prometheus coleta
```

O Kubernetes usa os dois primeiros sozinho: veja `livenessProbe` (`/healthz`) e `readinessProbe` (`/readyz`) em `charts/web-app/templates/deployment.yaml`. Se o `/readyz` falhar, o pod **sai do Service** e para de receber tráfego, sem ser reiniciado.

**2. Endpoints do Service (camada de rede do Kubernetes):**

```bash
kubectl -n web-helm-dev get svc
kubectl -n web-helm-dev get endpointslices -o wide   # os IPs dos pods prontos atrás do Service
kubectl -n web-helm-dev get pods -o wide             # compare os IPs
```

**3. Veja o endpoint sumir quando o pod não está pronto:**

```bash
kubectl -n web-helm-dev scale deploy --all --replicas=0
kubectl -n web-helm-dev get endpointslices -o yaml | grep -A3 conditions   # vazio, ou "ready: false"
curl -s -o /dev/null -w '%{http_code}\n' http://helm-dev.localhost:8080/   # 503: nenhum endpoint pronto
```

O Argo CD (selfHeal) volta as réplicas sozinho em segundos, às vezes antes de você olhar: é o GitOps desfazendo a mudança manual. Enquanto o pod novo não passa no `/readyz`, ele aparece no EndpointSlice com `ready: false` e o Traefik continua respondendo **503**.

**4. Endpoint da API do próprio Kubernetes:**

```bash
kubectl cluster-info                       # o endpoint do API server: https://127.0.0.1:6550
kubectl get --raw /readyz?verbose | tail -3
```

## Exercícios

1. Num `curl -v` para `/api/info`, identifique: método, endpoint (host + caminho), cabeçalhos e código de status.
2. Por que um load balancer (ALB, Traefik) precisa de um endpoint de health check separado da página inicial?
3. Pesquise: qual a diferença entre um **VPC Endpoint do tipo Gateway** (S3, DynamoDB) e do tipo **Interface** (PrivateLink)? Ligue com a seção de redes do plano de estudos.
