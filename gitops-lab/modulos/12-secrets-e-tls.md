# Módulo 12 — Secrets (Opaque, base64 e cia.) e SSL/TLS

**Objetivo:** entender o que um Secret do Kubernetes protege (e o que **não** protege), conhecer os tipos de Secret, e publicar uma app em HTTPS com uma CA interna emitida pelo **cert-manager**.

## Parte 1 — base64 não é criptografia

Um Secret guarda os valores em **base64**. Base64 é só uma **codificação** (troca o formato para caber em texto), não uma **criptografia** (que exige uma chave para abrir). Qualquer pessoa que leia o YAML decodifica em um segundo:

```bash
echo -n 'Lab-Senha-123' | base64          # TGFiLVNlbmhhLTEyMw==
echo 'TGFiLVNlbmhhLTEyMw==' | base64 -d   # Lab-Senha-123
```

| Conceito | O que é | Precisa de chave? | Exemplo |
|---|---|---|---|
| **Codificação** | Muda o formato | Não | base64, URL encoding, hex |
| **Hash** | Resumo de mão única, não volta | Não (só compara) | SHA-256, bcrypt (senhas de usuário) |
| **Criptografia** | Embaralha; só quem tem a chave lê | **Sim** | AES (KMS), RSA, TLS |

Então, o que protege um Secret de verdade?

1. **RBAC:** quem pode dar `get secrets` no namespace (o papel `view` não pode; veja a seção de identidade do plano).
2. **Criptografia em repouso no etcd:** no EKS/AKS, ligada com KMS / Key Vault; no k3s, `--secrets-encryption`.
3. **Não guardar o Secret no Git:** use um cofre (Vault, módulo 9; AWS Secrets Manager; Infisical) ou o **Sealed Secrets**/**SOPS**, que guardam no Git uma versão criptografada.

## Parte 2 — Os tipos de Secret

| `type` | Para quê | Chaves obrigatórias |
|---|---|---|
| `Opaque` | Qualquer coisa (o padrão) | nenhuma |
| `kubernetes.io/basic-auth` | Usuário e senha | `username` e/ou `password` (pelo menos uma) |
| `kubernetes.io/tls` | Certificado e chave privada | `tls.crt` **e** `tls.key` |
| `kubernetes.io/dockerconfigjson` | Login em registry (Nexus, ECR, ACR) para `imagePullSecrets` | `.dockerconfigjson` |
| `kubernetes.io/ssh-auth` | Chave SSH (ex.: Argo CD lendo repo por SSH) | `ssh-privatekey` |
| `kubernetes.io/service-account-token` | Token de uma ServiceAccount (legado) | gerado pelo cluster |

`data:` recebe os valores **já em base64**; `stringData:` recebe **texto** e o Kubernetes converte ao gravar. Ao ler (`kubectl get secret -o yaml`), tudo aparece em `data:`, em base64.

```bash
cd gitops-lab
kubectl apply -f labs/secrets-tls/01-secrets-tipos.yaml
kubectl -n tls-lab get secrets                                   # coluna TYPE
kubectl -n tls-lab get secret opaque-stringdata -o yaml          # stringData virou data em base64
kubectl -n tls-lab get secret opaque-data -o jsonpath='{.data.senha}' | base64 -d; echo
kubectl -n tls-lab get secret registry-exemplo -o jsonpath='{.data.\.dockerconfigjson}' | base64 -d | jq
```

O tipo valida o conteúdo. Tente criar um Secret `kubernetes.io/tls` só com o certificado: o Kubernetes recusa, porque o tipo exige as duas chaves.

```bash
kubectl -n tls-lab create secret generic tls-incompleto --type=kubernetes.io/tls --from-literal=tls.crt=x
# error: ... data[tls.key]: Required value
```

## Parte 3 — SSL/TLS em uma página

**TLS** (o nome novo do SSL; "SSL" ficou como apelido) faz duas coisas: **criptografa** o tráfego e **prova a identidade** do servidor com um **certificado**.

- O certificado tem: o **nome** do site (CN/SAN, ex.: `app.empresa.com`), a **validade**, a **chave pública** e a **assinatura de quem emitiu** (a CA).
- O cliente confia no certificado se conseguir montar a **cadeia** até uma **CA raiz** que ele já conhece: site → intermediária → raiz.
- CA **pública** (Let's Encrypt, DigiCert): navegadores confiam sozinhos. CA **interna** (da empresa): é preciso instalar a raiz nas máquinas e nos containers. É o caso da inspeção TLS do proxy corporativo (módulo 8).
- **mTLS:** os dois lados apresentam certificado (comum entre microsserviços e em APIs de bancos).

| Erro comum | O que significa |
|---|---|
| `certificate has expired` | Venceu. Automatize a renovação (cert-manager, ACM) |
| `x509: certificate signed by unknown authority` | O cliente não conhece a CA (instale a raiz) |
| `certificate is valid for X, not Y` | O nome acessado não está no SAN do certificado |
| `handshake failure` / `protocol version` | Cliente e servidor não têm versão TLS ou cifra em comum (TLS 1.0/1.1 foram desligados) |

## Parte 4 — HTTPS no lab com cert-manager

O **cert-manager** emite e renova certificados dentro do cluster, a partir de um *Issuer* (Let's Encrypt, uma CA interna, Vault, ACM PCA). Aqui montamos uma **CA interna** como a de uma empresa.

```bash
helm repo add jetstack https://charts.jetstack.io && helm repo update jetstack
helm upgrade --install cert-manager jetstack/cert-manager -n cert-manager --create-namespace \
  --version v1.21.3 --set crds.enabled=true --wait

kubectl apply -f labs/secrets-tls/02-ca-e-certificado.yaml
kubectl get certificate -A                      # READY = True para lab-ca e tls-demo
kubectl apply -f labs/secrets-tls/03-app-https.yaml
```

Teste confiando **só** na CA do lab:

```bash
kubectl -n cert-manager get secret lab-ca -o jsonpath='{.data.ca\.crt}' | base64 -d > lab-ca.crt
curl --cacert lab-ca.crt https://tls-demo.localhost:8443/      # funciona: cadeia válida
curl https://tls-demo.localhost:8443/                          # falha: "unable to get local issuer certificate"
openssl s_client -connect localhost:8443 -servername tls-demo.localhost </dev/null 2>/dev/null \
  | openssl x509 -noout -subject -issuer -dates -ext subjectAltName
```

No navegador, `https://tls-demo.localhost:8443` mostra o aviso de certificado: o navegador não conhece a "Lab Root CA". Em uma empresa, a raiz interna é distribuída por GPO/MDM e o aviso some.

## Exercícios

1. Mude `duration` do `tls-demo` para `2h` e `renewBefore` para `1h`. Veja o cert-manager renovar (`kubectl -n tls-lab describe certificate tls-demo`, campo `Renewal Time`).
2. Apague o Secret `tls-demo-cert`. O cert-manager o recria em segundos: o Certificate é a "fonte da verdade", igual ao GitOps.
3. Adicione `outro.localhost` em `dnsNames` e acesse `https://outro.localhost:8443` (crie a regra no Ingress).
4. Responda: por que **não** basta "esconder" a senha em base64 num `values.yaml` do Git?

## Limpar

```bash
kubectl delete ns tls-lab
kubectl delete -f labs/secrets-tls/02-ca-e-certificado.yaml --ignore-not-found
helm uninstall cert-manager -n cert-manager && kubectl delete ns cert-manager
```
