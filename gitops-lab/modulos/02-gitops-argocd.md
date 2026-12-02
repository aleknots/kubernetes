# Módulo 2 — GitOps com Argo CD

**Objetivo:** sentir na prática que o Git manda no cluster.

## Conceitos em uma frase

| Termo | O que significa |
|---|---|
| **Application** | "Pegue a pasta X do repositório Y e aplique no namespace Z." |
| **Sync status** | `Synced` = cluster igual ao Git. `OutOfSync` = existe diferença. |
| **Health status** | `Healthy` = os recursos estão funcionando (pods prontos etc.). |
| **Drift** | Alguém mudou o cluster na mão e ele "derivou" do Git. |
| **selfHeal** | O Argo CD desfaz o drift automaticamente. |
| **prune** | Apagou do Git? O Argo CD apaga do cluster. |

## Antes de começar

```bash
argocd login argocd.localhost:8080 --plaintext --grpc-web --username admin
argocd app list
```

Abra também http://argocd.localhost:8080 e clique em `web-helm-dev` para ver a árvore de recursos.

## Exercícios

**1. Mude o Git, veja o cluster mudar**

1. Edite `charts/web-app/values-dev.yaml` e troque `message` e `color` (ex.: `"#c62828"`, vermelho).
2. Commit e push:
   ```bash
   git add -A && git commit -m "dev: nova mensagem" && git push
   ```
3. Em até 60 segundos, `web-helm-dev` fica `OutOfSync`, sincroniza e volta a `Synced`.
4. Recarregue http://helm-dev.localhost:8080.

Para não esperar: `argocd app sync web-helm-dev` (ou o botão *Refresh* na interface).

**2. Provoque um drift e veja o selfHeal**

```bash
kubectl -n web-helm-prd scale deploy web-helm-prd --replicas=5
kubectl -n web-helm-prd get pods -w
```

Por alguns segundos você verá 5 pods; o Argo CD percebe que o Git diz 2 e volta para 2. **No GitOps, mudança na mão não dura.** Em um banco, isso é o que garante que produção é exatamente o que foi aprovado no Git.

**3. Veja o prune**

1. Mova `argocd/apps/02-web-helm-prd.yaml` para fora da pasta `apps/` (ou apague) e faça push.
2. A aplicação `web-helm-prd` e o namespace somem.
3. Volte o arquivo (`git revert HEAD && git push`) e tudo é recriado.

**4. Rollback do jeito GitOps**

1. Faça uma mudança "ruim" em `values-dev.yaml`: `image.tag: "nao-existe"`, push.
2. Os pods novos ficam em `ImagePullBackOff` (a imagem não existe). Os antigos continuam de pé, porque o rolling update espera os novos ficarem prontos.
3. Desfaça com o Git, não com o cluster:
   ```bash
   git revert HEAD && git push
   ```

O histórico do Git vira sua trilha de auditoria: quem mudou, quando, e o que foi revertido.

**5. Desligue o autopilot**

Na interface, em `web-kustomize-dev` → *Details* → desative *Self Heal*. Escale na mão e veja que agora o drift fica (aparece `OutOfSync`, mas ninguém corrige). Reative depois. É assim que muitas empresas operam produção: Argo CD **avisa** a diferença e um humano decide sincronizar.

## Para fixar

- Git = fonte da verdade; cluster = cópia.
- Rollback = `git revert`, não `kubectl`.
- Apagar o cluster inteiro não perde nada (`scripts/destruir-lab.sh` e depois 01 → 03).
