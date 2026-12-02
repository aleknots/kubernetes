# Módulo 16 — AWS: EC2 criptografada, CloudFront + WAF, Transit Gateway, Direct Connect, SD-WAN e Bedrock

**Objetivo:** transformar em código (Terraform) os serviços de rede e segurança da AWS que aparecem nos clientes, ler e validar sem gastar nada, e aplicar só quando quiser praticar na sua conta (destruindo no mesmo dia).

Os exemplos ficam em `labs/aws/`. Sem conta AWS, dá para fazer tudo até o `validate`:

```bash
cd gitops-lab/labs/aws/01-ec2-criptografada
terraform init -backend=false && terraform validate      # repita nas pastas 02 e 03
```

Com conta: `terraform init && terraform plan`, depois `apply` e, no fim, **`terraform destroy`**. Crie antes um **AWS Budget** com alerta (seção 7 do plano).

## 1. EC2 criptografada (`01-ec2-criptografada/`)

| Peça | O que faz |
|---|---|
| `aws_kms_key` | Uma chave **KMS** sua (CMK), com rotação anual automática. Quem pode usar a chave é definido na *key policy* e no IAM |
| `aws_ebs_encryption_by_default` + `aws_ebs_default_kms_key` | Liga a criptografia **por padrão** na região: todo disco novo nasce criptografado com a sua chave |
| `root_block_device { encrypted = true, kms_key_id = ... }` | O disco da EC2 explicitamente criptografado |
| `metadata_options { http_tokens = "required" }` | **IMDSv2** obrigatório: protege as credenciais da instância contra SSRF |

Analogia: **VM Encryption** no vSphere com a chave no KMS do cliente, ou BitLocker com a chave no AD. Auditoria de banco cobra: "todos os volumes estão criptografados com chave gerenciada pelo cliente e com rotação?". Esse código é a resposta.

## 2. CloudFront + WAF (`02-cloudfront-waf/`)

```mermaid
flowchart LR
    U[Usuário] -->|HTTPS| CF[CloudFront<br/>CDN na borda]
    WAF[WAF<br/>regras OWASP + limite por IP] -.protege.- CF
    CF -->|OAC, assinado| S3[(S3 privado)]
```

- **CloudFront** guarda cópias do conteúdo perto do usuário e só fala com o S3 por **Origin Access Control** (o bucket continua privado).
- **WAF** com regras gerenciadas da AWS (`CommonRuleSet` ≈ OWASP Top 10, `KnownBadInputs`) e uma regra de **limite de taxa por IP**. WAF e certificados do CloudFront ficam sempre em **us-east-1**.
- **Response headers policy** aplica na borda os cabeçalhos do módulo 6: **CSP**, **HSTS**, `X-Frame-Options` e **CORS** liberando só `https://app.lab.example.com`.

Exercício: depois do `apply`, rode `curl -sI <url>` e encontre `content-security-policy` e `strict-transport-security`. Mande 600 requisições em 1 minuto (`for i in $(seq 600); do curl -s -o /dev/null -w '%{http_code}\n' <url>; done | sort | uniq -c`) e veja o WAF responder **403** quando o limite estoura.

## 3. Transit Gateway (`03-transit-gateway/`)

Duas VPCs (`app` 10.10.0.0/16 e `dados` 10.20.0.0/16) anexadas a um **Transit Gateway** com propagação automática de rotas. Em cada VPC, a rota `10.0.0.0/8 → TGW` manda o tráfego interno para o hub. Sem o TGW, cada par de VPCs precisaria de um *peering* (com 10 VPCs, 45 peerings).

Exercícios: acrescente uma terceira VPC no mapa `vpcs` e veja o `plan` criar só o novo anexo; pesquise **TGW route tables** separadas para isolar PRD de DEV.

## 4. Direct Connect e SD-WAN (sem Terraform, porque envolvem circuito físico)

| | VPN Site-to-Site | **Direct Connect (DX)** | **SD-WAN** |
|---|---|---|---|
| Liga | Datacenter ↔ AWS pela internet, criptografado (IPsec) | Datacenter ↔ AWS por **link dedicado** (1, 10 ou 100 Gbps) num ponto de presença | Filiais ↔ datacenter/nuvem, escolhendo o melhor caminho (MPLS, internet, 4G/5G) |
| Latência | Varia com a internet | Estável e previsível | Depende do caminho escolhido |
| Tempo para ter | Minutos | Semanas (contrato com operadora) | Projeto de rede |
| Na AWS | `aws_vpn_connection` no TGW | *Connection* → *Direct Connect Gateway* → TGW | Appliances SD-WAN conectados ao TGW (**TGW Connect**) ou **AWS Cloud WAN** |

Desenho típico de montadora ou mineradora: fábricas e minas pela **SD-WAN** → datacenter → **Direct Connect** (com VPN de backup) → **Transit Gateway** → VPCs.

## 5. Bedrock (IA generativa na conta do cliente)

O **Amazon Bedrock** dá acesso por API a modelos de IA (Anthropic Claude, Amazon Nova, Llama e outros) sem gerenciar GPU; os dados ficam na conta e na região do cliente. Depois de liberar o modelo no console (*Bedrock → Model access*):

```bash
aws bedrock list-foundation-models --region us-east-1 --query 'modelSummaries[].modelId' --output text | tr '\t' '\n' | head
aws bedrock-runtime converse --region us-east-1 \
  --model-id <id-do-modelo-liberado> \
  --messages '[{"role":"user","content":[{"text":"Explique o que é um error budget em 3 frases."}]}]' \
  --query 'output.message.content[0].text' --output text
```

Permissão mínima no IAM: `bedrock:InvokeModel` (e `bedrock:Converse`) só no ARN do modelo usado. Ideias de uso em SRE: resumir postmortems, explicar logs de erro, classificar chamados. Para não vazar dado sensível, use **VPC Endpoint** do Bedrock (F9) e os **Guardrails**.

## Custos (se aplicar)

EC2 t3.micro e KMS custam centavos por dia; CloudFront e WAF têm cobrança por requisição e por regra (alguns dólares por mês); **Transit Gateway cobra por anexo por hora** (cada VPC anexada) e é o mais caro dos três. Rode `terraform destroy` em cada pasta ao terminar.
