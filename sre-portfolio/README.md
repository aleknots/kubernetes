# SRE Portfolio

Site estático (HTML5 e CSS3) que apresenta projetos de SRE, DevOps e nuvem, servido por Nginx e publicado no Kubernetes. Também está cadastrado no catálogo do Backstage (`catalog-info.yaml`).

## Arquivos

| Arquivo | Objetivo |
| --- | --- |
| `src/index.html`, `src/styles.css` | O site |
| `Dockerfile` | Imagem `nginx:alpine` com o site em `/usr/share/nginx/html` |
| `k8s/deployment.yaml` | Deployment (2 réplicas, limites de 100m CPU / 64 MiB) e Service ClusterIP na porta 80 |
| `catalog-info.yaml` | Componente `sre-portfolio` para o Backstage |

## Rodar só com Docker

```bash
cd sre-portfolio
docker build -t sre-portfolio:local .
docker run -d --name sre-portfolio -p 8082:80 sre-portfolio:local
# http://localhost:8082
docker rm -f sre-portfolio
```

## Rodar no Kubernetes

A imagem publicada é `aleknots/sre-portfolio:v1` (Docker Hub):

```bash
kubectl apply -f k8s/deployment.yaml
kubectl rollout status deploy/sre-portfolio
kubectl port-forward svc/sre-portfolio 8082:80
# http://localhost:8082
```

Para testar uma alteração local num cluster k3d sem publicar a imagem:

```bash
docker build -t aleknots/sre-portfolio:dev .
k3d image import aleknots/sre-portfolio:dev -c <seu-cluster>
kubectl set image deploy/sre-portfolio sre-portfolio=aleknots/sre-portfolio:dev
kubectl patch deploy sre-portfolio -p '{"spec":{"template":{"spec":{"containers":[{"name":"sre-portfolio","imagePullPolicy":"IfNotPresent"}]}}}}'
```

Para remover: `kubectl delete -f k8s/deployment.yaml`.

## Licença

Distribuído sob a [Licença MIT](../LICENSE).
