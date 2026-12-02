# Módulo 11 — Bancos de dados: PostgreSQL, MySQL e MongoDB

**Objetivo:** subir os três bancos mais comuns nos clientes, conectar, criar dados, fazer backup e restaurar, e entender quando cada um é usado.

## Os três em uma tabela

| | PostgreSQL | MySQL | MongoDB |
|---|---|---|---|
| Tipo | Relacional (SQL) | Relacional (SQL) | Documentos (NoSQL), JSON/BSON |
| Onde aparece | Apps novas, Backstage, SonarQube, Keycloak, Graylog | Apps web legadas, WordPress, muitos ERPs | Apps com esquema flexível, catálogos, logs (Graylog) |
| Porta | 5432 | 3306 | 27017 |
| Cliente | `psql` | `mysql` | `mongosh` |
| Backup lógico | `pg_dump` / `pg_restore` | `mysqldump` | `mongodump` / `mongorestore` |
| Na AWS | RDS / Aurora PostgreSQL | RDS / Aurora MySQL | DocumentDB (compatível) ou MongoDB Atlas |
| Na Azure | Azure Database for PostgreSQL | Azure Database for MySQL | Cosmos DB (API MongoDB) |
| Analogia | "SQL Server open source" com mais recursos | O banco "do LAMP" | Uma pasta de documentos JSON indexados |

**Relacional x documentos:** no relacional os dados ficam em **tabelas** com colunas fixas e relacionamentos (chaves estrangeiras, `JOIN`); no MongoDB ficam em **coleções** de documentos JSON, e cada documento pode ter campos diferentes.

## Por que StatefulSet (e não Deployment)?

Banco de dados guarda estado. O `StatefulSet` dá a cada pod um **nome fixo** (`postgres-0`) e um **disco próprio** (`volumeClaimTemplates` → PVC), que continua existindo se o pod morrer. Em produção, na nuvem, o mais comum é **não** rodar o banco no cluster e usar o serviço gerenciado (RDS, Azure Database), que cuida de backup, alta disponibilidade e patches.

## Subir os bancos

```bash
cd gitops-lab
kubectl apply -k labs/bancos/        # namespace + Secrets + Services + StatefulSets dos três
kubectl -n bancos get pods -w        # espere os três ficarem 1/1 Running (~1 min)
kubectl -n bancos get pvc            # um disco por banco
```

Memória: os três juntos usam cerca de 1 GB (MongoDB e MySQL ~500 MB cada; PostgreSQL bem menos). Para subir um só: `kubectl apply -f labs/bancos/namespace.yaml -f labs/bancos/postgres.yaml`.

## PostgreSQL

```bash
kubectl -n bancos exec -it postgres-0 -- psql -U app -d loja
```

```sql
CREATE TABLE produto (id SERIAL PRIMARY KEY, nome TEXT NOT NULL, preco NUMERIC(10,2));
INSERT INTO produto (nome, preco) VALUES ('Teclado', 199.90), ('Mouse', 89.90);
SELECT * FROM produto;
\dt        -- lista tabelas
\q         -- sai
```

Backup e restauração:

```bash
kubectl -n bancos exec postgres-0 -- pg_dump -U app -d loja > loja.sql      # backup no seu notebook
kubectl -n bancos exec postgres-0 -- psql -U app -d loja -c "DROP TABLE produto;"
kubectl -n bancos exec -i postgres-0 -- psql -U app -d loja < loja.sql      # restaura
kubectl -n bancos exec postgres-0 -- psql -U app -d loja -c "SELECT count(*) FROM produto;"
```

## MySQL

```bash
kubectl -n bancos exec -it mysql-0 -- mysql -uapp -pLab-Mysql-123 loja
```

```sql
CREATE TABLE produto (id INT AUTO_INCREMENT PRIMARY KEY, nome VARCHAR(100), preco DECIMAL(10,2));
INSERT INTO produto (nome, preco) VALUES ('Monitor', 999.00);
SELECT * FROM produto;
SHOW TABLES;
```

Backup: `kubectl -n bancos exec mysql-0 -- sh -c 'mysqldump -uapp -p"$MYSQL_PASSWORD" loja' > loja-mysql.sql`

## MongoDB

```bash
kubectl -n bancos exec -it mongodb-0 -- mongosh -u admin -p Lab-Mongo-123
```

```javascript
use loja
db.produtos.insertMany([
  { nome: "Notebook", preco: 4500, tags: ["eletronico", "promo"] },
  { nome: "Cadeira", preco: 800, dimensoes: { altura: 120 } }   // campos diferentes: tudo bem
])
db.produtos.find({ preco: { $gt: 1000 } })
db.produtos.createIndex({ nome: 1 })
```

Backup: `kubectl -n bancos exec mongodb-0 -- mongodump -u admin -p Lab-Mongo-123 --archive > loja.mongo.archive`

## Como a aplicação se conecta

Dentro do cluster, a aplicação usa o **nome do Service** (DNS interno), nunca o IP do pod:

| Banco | Connection string |
|---|---|
| PostgreSQL | `postgresql://app:<senha>@postgres.bancos.svc.cluster.local:5432/loja` |
| MySQL | `mysql://app:<senha>@mysql.bancos.svc.cluster.local:3306/loja` |
| MongoDB | `mongodb://admin:<senha>@mongodb.bancos.svc.cluster.local:27017/?authSource=admin` |

A senha vem do Secret (veja o módulo 12) ou, melhor, do cofre (Vault, módulo 9). Do seu notebook, use port-forward: `kubectl -n bancos port-forward svc/postgres 5432:5432` e conecte com DBeaver, pgAdmin ou `psql -h localhost`.

Para ver uma aplicação de verdade usando estes bancos, com tela de "Parabéns" e tela de erro, siga o [módulo 17](17-app-de-teste-sucesso-e-erro.md).

## Exercícios

1. Apague o pod `postgres-0` (`kubectl -n bancos delete pod postgres-0`). Ele volta com o mesmo nome e **os dados continuam** (estão no PVC). Agora faça o mesmo com um Deployment sem volume e compare.
2. Faça backup dos três bancos, apague o namespace inteiro (`kubectl delete ns bancos`), suba de novo e restaure os backups.
3. Responda: num cliente bancário, por que o banco de produção fica num serviço gerenciado (RDS) com **criptografia em repouso (KMS)**, backup automático e **Multi-AZ**, e não num StatefulSet?

## Limpar

```bash
kubectl delete -k labs/bancos/     # os PVCs são apagados junto com o namespace
```
