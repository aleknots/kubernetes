-- =============================================================================
-- Inicialização dos bancos de dados da esteira local (PostgreSQL 16)
-- Executado automaticamente na primeira inicialização do volume postgres_data.
-- Um único PostgreSQL atende Bitbucket, Bamboo e SonarQube para economizar RAM.
-- =============================================================================

CREATE USER bitbucket WITH PASSWORD 'bitbucket_lab_pass';
CREATE DATABASE bitbucket WITH OWNER bitbucket ENCODING 'UTF8' TEMPLATE template0;
GRANT ALL PRIVILEGES ON DATABASE bitbucket TO bitbucket;

CREATE USER bamboo WITH PASSWORD 'bamboo_lab_pass';
CREATE DATABASE bamboo WITH OWNER bamboo ENCODING 'UTF8' TEMPLATE template0;
GRANT ALL PRIVILEGES ON DATABASE bamboo TO bamboo;

CREATE USER sonarqube WITH PASSWORD 'sonarqube_lab_pass';
CREATE DATABASE sonarqube WITH OWNER sonarqube ENCODING 'UTF8' TEMPLATE template0;
GRANT ALL PRIVILEGES ON DATABASE sonarqube TO sonarqube;
