# Módulo 13 — Keycloak: SSO, OIDC e tokens

**Objetivo:** subir um Keycloak com um realm pronto, obter tokens pelos fluxos mais usados, ler o JWT e entender como Argo CD, Grafana, Backstage e APIs usam o Keycloak para login único (SSO).

## Conceitos

| Termo | O que é | Analogia com o AD |
|---|---|---|
| **Realm** | Um "domínio" isolado: usuários, grupos, clientes e regras próprias | Uma floresta/domínio |
| **Client** | Uma aplicação que confia no Keycloak para autenticar | Um serviço que usa Kerberos/ADFS |
| **User / Group / Role** | Pessoa, grupo e papel (permissão nomeada) | Usuário, grupo de segurança, delegação |
| **Identity provider / Federação** | Keycloak buscar usuários no AD por LDAP, ou delegar ao Entra ID | Trust entre domínios |
| **OIDC** | Protocolo moderno de login sobre OAuth 2.0; entrega **tokens JWT** | O "Kerberos da web" |
| **SAML** | Protocolo mais antigo, XML; ainda comum em apps corporativos | ADFS com SAML |

Fluxos OAuth/OIDC que você vai ver em todo lugar:

| Fluxo | Quem usa | Como funciona |
|---|---|---|
| **Authorization Code** (+ PKCE) | Pessoas, em apps web (Argo CD, Grafana) | O navegador vai ao Keycloak, a pessoa faz login, a app troca um código por tokens |
| **Client Credentials** | Sistema chamando sistema (pipeline, robô) | A app manda `client_id` + `client_secret` e recebe um token, sem usuário |
| Password (Direct Access) | Só em laboratório e scripts antigos | Usuário e senha direto na API; **evite em produção** |

## Subir

```bash
cd gitops-lab
kubectl apply -f labs/keycloak/keycloak.yaml
kubectl -n keycloak rollout status deploy/keycloak --timeout=300s   # ~1-2 min, usa ~700 MB
```

Console: http://keycloak.localhost:8080 → usuário `admin`, senha `Lab-Keycloak-123`. Troque o realm no canto superior esquerdo para **lab** e veja usuários, grupos e o client `app-web`. Tudo foi criado pelo arquivo `labs/keycloak/keycloak.yaml` (realm como código).

## Tokens na prática

Descoberta OIDC: todo provedor publica sua configuração neste endpoint (lembra do F9?):

```bash
KC=http://keycloak.localhost:8080/realms/lab
curl -s $KC/.well-known/openid-configuration | jq '{issuer, token_endpoint, jwks_uri}'
```

**Client Credentials** (sistema para sistema):

```bash
TOKEN=$(curl -s -X POST $KC/protocol/openid-connect/token \
  -d grant_type=client_credentials -d client_id=app-web -d client_secret=Lab-Client-Secret-123 | jq -r .access_token)
echo "$TOKEN" | cut -c1-60
```

**Password** (só para estudo), com o usuário `estudante`:

```bash
TOKEN=$(curl -s -X POST $KC/protocol/openid-connect/token \
  -d grant_type=password -d client_id=app-web -d client_secret=Lab-Client-Secret-123 \
  -d username=estudante -d password=Lab-Estudante-123 -d scope=openid | jq -r .access_token)
```

**Ler o JWT:** ele tem 3 partes separadas por ponto (cabeçalho.payload.assinatura), em base64url. O payload não é secreto, é só **assinado** (módulo 12: codificação não é criptografia):

```bash
echo "$TOKEN" | cut -d. -f2 | tr '_-' '/+' | base64 -d 2>/dev/null | jq '{iss, sub, preferred_username, groups, realm_access, exp}'
```

Você vai ver `groups: ["sre"]` e o papel `operador`. É esse `groups` que o Argo CD e o Grafana leem para dar permissão (RBAC).

**Validar o token** (o que uma API faz a cada chamada):

```bash
curl -s $KC/protocol/openid-connect/userinfo -H "Authorization: Bearer $TOKEN" | jq
```

Espere 5 minutos (`accessTokenLifespan: 300`) e repita: `401`. Token expirado é a causa número 1 de "401 do nada" (veja o módulo 6).

## Como os produtos usam o Keycloak

**Argo CD** (trecho do `argocd-cm` e do `argocd-rbac-cm` num ambiente real):

```yaml
# argocd-cm
url: https://argocd.empresa.com
oidc.config: |
  name: Keycloak
  issuer: https://sso.empresa.com/realms/empresa
  clientID: argocd
  clientSecret: $oidc.keycloak.clientSecret     # referência a um Secret, nunca o valor
  requestedScopes: ["openid", "profile", "email", "groups"]
# argocd-rbac-cm
policy.csv: |
  g, sre, role:admin
  g, suporte-n1, role:readonly
```

O mesmo padrão (issuer + client + claim `groups` → papel) vale para **Grafana** (`auth.generic_oauth`), **Backstage** (provider `oidc`), **Rancher**, **SonarQube** e **Kubernetes** (`--oidc-issuer-url` no API server). Na AWS, o mesmo papel é do **IAM Identity Center**; na Azure, do **Entra ID**.

## Exercícios

1. Crie um usuário `n1` no grupo `suporte-n1`, gere um token e compare o claim `realm_access.roles` com o do `estudante`.
2. No client `app-web`, desligue **Direct access grants** e tente o fluxo password de novo: `unauthorized_client`.
3. Em **Realm settings → Tokens**, mude a vida do token para 1 minuto e veja o `exp` mudar.
4. Pesquise: **rotação de senhas** de contas de serviço com Keycloak + Vault (módulo 9) e por que *client secrets* também precisam de rotação.

## Limpar

```bash
kubectl delete ns keycloak
```
