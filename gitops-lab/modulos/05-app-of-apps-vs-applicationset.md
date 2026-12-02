# Módulo 5 — App of Apps x ApplicationSet

**Objetivo:** usar os dois padrões e saber escolher.

## O problema

Com 3 apps e 3 ambientes, você já tem 9 Applications. Com 30 clientes, cadastrar à mão vira o caos. Os dois padrões resolvem isso.

## No lab, você está usando os dois

| | App of Apps | ApplicationSet |
|---|---|---|
| Arquivo | `argocd/root-app.yaml` → `argocd/apps/*.yaml` | `argocd/apps/03-web-kustomize-appset.yaml` |
| Como funciona | Uma Application "mãe" aplica arquivos de Application escritos à mão | Um **gerador** cria Applications a partir de um molde |
| Novo ambiente | Copiar e editar um YAML de Application | Criar uma pasta; a Application aparece sozinha |
| Controle por app | Total (cada uma tem seu arquivo) | Igual para todas (o molde) |
| Analogia | OU no AD com objetos criados um a um | Template do VMware com deploy em massa |

## Exercícios

**1. Veja a hierarquia**

Na interface do Argo CD, abra `gitops-lab-root`: ela "possui" as outras Applications. Abra o ApplicationSet:

```bash
kubectl -n argocd get applicationsets
kubectl -n argocd get applications          # web-kustomize-dev e -prd foram geradas pelo ApplicationSet
```

**2. Crie o ambiente HML sem escrever nenhuma Application**

```bash
cp -r kustomize/web-app/overlays/dev kustomize/web-app/overlays/hml
sed -i 's/kust-dev.localhost/kust-hml.localhost/' kustomize/web-app/overlays/hml/kustomization.yaml
sed -i 's/\[DEV\]/[HML]/; s/#6a1b9a/#00838f/' kustomize/web-app/overlays/hml/patch-deployment.yaml
git add -A && git commit -m "novo ambiente hml" && git push
```

Em até 3 minutos aparece `web-kustomize-hml`, e http://kust-hml.localhost:8080 responde. Apague a pasta, faça push, e o ambiente some.

**3. Faça o mesmo com App of Apps, para sentir a diferença**

Para um `web-helm-hml` você precisaria: criar `values-hml.yaml` **e** copiar `02-web-helm-prd.yaml` para `05-web-helm-hml.yaml` trocando nome, arquivo de valores e namespace. Mais trabalho, porém mais controle.

**4. Sync waves (ordem de instalação)**

Veja as anotações `argocd.argoproj.io/sync-wave` em `00-keda.yaml` (-1) e `04-keda-demo.yaml` (1). O `keda-demo` usa o recurso `ScaledObject`, que só existe depois que o KEDA instala suas CRDs. As ondas garantem a ordem: -1, depois 0, depois 1.

Detalhe importante: no App of Apps, o Argo CD só espera uma Application filha ficar saudável se souber calcular a saúde de uma Application. Isso é configurado em `argocd/values-argocd-8gb.yaml` (`resource.customizations.health.argoproj.io_Application`).

## Qual escolher?

- **Poucas apps, cada uma diferente:** App of Apps.
- **Muitas apps ou clusters seguindo o mesmo padrão** (um por cliente, um por pasta, um por cluster): ApplicationSet.
- **Muito comum na vida real:** App of Apps no topo (plataforma: KEDA, Ingress, monitoramento) e ApplicationSets embaixo (apps dos times).
