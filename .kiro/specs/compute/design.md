# Documento de Design — Módulo Compute (Moodle na AWS)

## Overview

Este documento descreve as decisões técnicas de implementação do módulo Terraform `compute`, responsável por provisionar uma instância EC2 com Amazon Linux 2023, instalar Docker Engine e Docker Compose v2, e implantar o Moodle 4.1 em contêiner conectado ao RDS PostgreSQL 15. O módulo integra-se aos módulos `networking` e `database` já existentes, respeitando as restrições do AWS Academy Learner Lab (sem recursos IAM próprios, sem Route 53, ACM ou CloudFront).

---

## Architecture

### Diagrama de Infraestrutura

```mermaid
graph TD
    Internet["Internet\n(0.0.0.0/0)"] -->|HTTP :80| ALB_SG

    subgraph VPC["VPC — 10.0.0.0/16"]
        subgraph PUB["Subnet Pública — us-east-1a (10.0.1.0/24)"]
            EC2["aws_instance.main\nt3.micro — Amazon Linux 2023\nLabInstanceProfile\nEIP: public_ip / public_dns"]
        end

        subgraph PRIV["Subnets Privadas — us-east-1a/b"]
            RDS["aws_db_instance.main\nPostgreSQL 15\ndb.t3.micro"]
        end

        EC2 -->|TCP :5432 — rede privada| RDS
    end

    ALB_SG["App Security Group\n:80 (0.0.0.0/0)\n:22 (IP autorizado)"] --> EC2
    DB_SG["DB Security Group\n:5432 (App SG only)"] --> RDS

    EC2 -->|user_data.sh| FLOW

    subgraph FLOW["Fluxo de inicialização — user_data.sh"]
        S1["1. Redireciona stdout/stderr\n   → /var/log/user-data.log"]
        S2["2. Cria swap 2 GB\n   (fallocate + mkswap + swapon)"]
        S3["3. Instala Docker Engine\n   (dnf install docker)"]
        S4["4. Instala Docker Compose v2\n   (dnf install docker-compose-plugin)"]
        S5["5. Clona repositório\n   branch: feature/terraform-aws\n   destino: /opt/moodle-app"]
        S6["6. Gera .env\n   chmod 600, aspas simples\n   em valores sensíveis"]
        S7["7. Aguarda RDS :5432\n   loop 60× (5 s) = timeout 5 min"]
        S8["8. docker compose up -d --build\n   docker-compose.aws.yml"]
        S9["9. Registra status final\n   /var/log/user-data.log"]

        S1 --> S2 --> S3 --> S4 --> S5 --> S6 --> S7 --> S8 --> S9
    end
```

### Fluxo de Dados entre Módulos

```
module.networking
  ├── public_subnet_ids[0]   ──► module.compute (public_subnet_id)
  └── app_security_group_id  ──► module.compute (app_security_group_id)

module.database
  ├── db_address             ──► module.compute (db_address)
  ├── db_port                ──► module.compute (db_port)
  └── db_name                ──► module.compute (db_name)

module.compute
  ├── public_ip              ──► módulo raiz (output / CI)
  └── public_dns             ──► módulo raiz (MOODLE_WWWROOT)
```

---

## Components and Interfaces

### Componentes a Criar ou Modificar

| Arquivo | Status | Ação |
|---|---|---|
| `terraform/modules/compute/main.tf` | Parcialmente implementado | Adicionar `user_data = templatefile(...)` |
| `terraform/modules/compute/variables.tf` | Parcialmente implementado | Adicionar 4 variáveis novas |
| `terraform/modules/compute/outputs.tf` | Vazio | Criar com `public_ip` e `public_dns` |
| `terraform/modules/compute/user_data.sh` | Vazio | Criar script completo |
| `terraform/main.tf` | Sem módulo compute | Adicionar bloco `module "compute"` |
| `terraform/variables.tf` | Parcialmente implementado | Adicionar 4 variáveis novas |
| `docker/entrypoint.sh` | Implementado | Ajustar verificação de exit code |
| `.gitattributes` | Ausente | Criar com regras eol=lf |

### Interfaces entre Componentes

**templatefile → user_data.sh**

O `main.tf` passa variáveis ao `user_data.sh` via `templatefile()`. As variáveis com sintaxe `${var_name}` são resolvidas pelo Terraform antes de enviar o script à EC2:

```
db_address       → ${db_address}
db_port          → ${db_port}
db_name          → ${db_name}
db_username      → ${db_username}
db_password      → ${db_password}
moodle_username  → ${moodle_username}
moodle_password  → ${moodle_password}
moodle_site_name → ${moodle_site_name}
repo_url         → ${repo_url}
```

**docker compose → entrypoint.sh**

O `docker-compose.aws.yml` já existente referencia o `entrypoint.sh` como ponto de entrada do contêiner. O `entrypoint.sh` recebe as variáveis de ambiente definidas no `.env` e executa o instalador PHP.

---

## Data Models

### Variáveis do Módulo Compute (`variables.tf`)

#### Variáveis existentes (manter sem alteração)

| Variável | Tipo | Sensitive | Descrição |
|---|---|---|---|
| `project_name` | `string` | não | Nome do projeto |
| `ec2_instance_type` | `string` | não | Tipo da instância EC2 |
| `public_subnet_id` | `string` | não | ID da subnet pública (vindo do Módulo_Networking) |
| `app_security_group_id` | `string` | não | ID do Security Group da aplicação |
| `db_address` | `string` | não | Endereço do RDS (vindo do Módulo_Database) |
| `db_port` | `number` | não | Porta do RDS |
| `db_name` | `string` | não | Nome do banco de dados |
| `db_username` | `string` | não | Usuário do banco de dados |
| `db_password` | `string` | **sim** | Senha do banco de dados — sem `default` |

#### Variáveis a adicionar

| Variável | Tipo | Sensitive | Default | Descrição |
|---|---|---|---|---|
| `moodle_username` | `string` | não | `"admin"` | Usuário administrador do Moodle |
| `moodle_password` | `string` | **sim** | — | Senha do administrador do Moodle — sem `default` |
| `moodle_site_name` | `string` | não | `"Moodle Challenge"` | Nome exibido no site |
| `repo_url` | `string` | não | — | URL do repositório para clone no user_data.sh |

### Variáveis do Módulo Raiz (`terraform/variables.tf`)

As quatro variáveis acima (`moodle_username`, `moodle_password`, `moodle_site_name`, `repo_url`) devem ser espelhadas no `variables.tf` raiz, com `moodle_password` declarada como `sensitive = true` e sem `default`.

### Outputs do Módulo Compute (`outputs.tf`)

| Output | Valor | Descrição |
|---|---|---|
| `public_ip` | `aws_instance.main.public_ip` | IP público da instância EC2 |
| `public_dns` | `aws_instance.main.public_dns` | DNS público da instância EC2 |

### Arquivo `.env` gerado na EC2

Localização: `/opt/moodle-app/docker/.env`  
Permissões: `600` (leitura restrita ao proprietário)

| Variável de Ambiente | Origem Terraform |
|---|---|
| `MOODLE_DATABASE_HOST` | `${db_address}` |
| `MOODLE_DATABASE_PORT_NUMBER` | `${db_port}` |
| `MOODLE_DATABASE_NAME` | `${db_name}` |
| `MOODLE_DATABASE_USER` | `${db_username}` |
| `MOODLE_DATABASE_PASSWORD` | `'${db_password}'` (aspas simples) |
| `MOODLE_USERNAME` | `${moodle_username}` |
| `MOODLE_PASSWORD` | `'${moodle_password}'` (aspas simples) |
| `MOODLE_SITE_NAME` | `${moodle_site_name}` |
| `MOODLE_WWWROOT` | `http://$(curl -s http://169.254.169.254/latest/meta-data/public-hostname)` |

> **Decisão de design:** `MOODLE_WWWROOT` não pode ser interpolado pelo Terraform porque o DNS público só é conhecido após o provisionamento da EC2. O script resolve o DNS em runtime via IMDSv1 (`169.254.169.254`). Se o IMDSv2 estiver habilitado, substituir pelo comando com token.

---

## Design Detalhado por Arquivo

### 1. `terraform/modules/compute/main.tf` — Adição do user_data

O bloco `aws_instance` existente já está correto. É necessário adicionar o atributo `user_data`:

```hcl
user_data = templatefile("${path.module}/user_data.sh", {
  db_address       = var.db_address
  db_port          = var.db_port
  db_name          = var.db_name
  db_username      = var.db_username
  db_password      = var.db_password
  moodle_username  = var.moodle_username
  moodle_password  = var.moodle_password
  moodle_site_name = var.moodle_site_name
  repo_url         = var.repo_url
})
```

Adicionar também `user_data_replace_on_change = false` para evitar substituição acidental da instância ao alterar variáveis após o deploy inicial.

### 2. `terraform/modules/compute/user_data.sh` — Lógica Sequencial Completa

#### Seção 1 — Cabeçalho e redirecionamento de logs

```bash
#!/bin/bash
set -euo pipefail
exec > /var/log/user-data.log 2>&1
echo "=== Início do user_data: $(date) ==="
```

`set -euo pipefail` garante que qualquer comando com falha interrompe o script imediatamente, `u` trata variáveis não definidas como erro, e `pipefail` propaga erros em pipes.

#### Seção 2 — Criação e ativação do swap (2 GB)

```bash
echo "--- Criando swap 2 GB ---"
fallocate -l 2G /swapfile
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab
echo "Swap ativado."
```

O swap reduz o risco de OOM durante o build da imagem Docker (que carrega múltiplas camadas em memória).

#### Seção 3 — Instalação do Docker Engine

```bash
echo "--- Instalando Docker Engine ---"
dnf install -y docker
systemctl enable --now docker
echo "Docker instalado e iniciado."
```

O Amazon Linux 2023 inclui o pacote `docker` em seus repositórios oficiais. `systemctl enable --now` habilita e inicia o serviço em um único comando.

#### Seção 4 — Instalação do Docker Compose v2

```bash
echo "--- Instalando Docker Compose v2 ---"
dnf install -y docker-compose-plugin
# Verifica disponibilidade do plugin
docker compose version
echo "Docker Compose v2 instalado."
```

O pacote `docker-compose-plugin` está disponível nos repositórios do Amazon Linux 2023 e instala o plugin em `/usr/libexec/docker/cli-plugins/docker-compose`, tornando-o acessível como `docker compose` (sem hífen) para o usuário `root`. Não é necessário adicionar `ec2-user` ao grupo `docker` pois o user_data executa como root.

> **Nota de segurança:** Manter o `ec2-user` fora do grupo `docker` é deliberado — a associação ao grupo docker equivale a acesso root ao host via montagem de volumes. Caso seja necessário para operações manuais, documentar o risco no próprio script.

#### Seção 5 — Clone do repositório

```bash
echo "--- Clonando repositório ---"
dnf install -y git
git clone --branch feature/terraform-aws --depth 1 ${repo_url} /opt/moodle-app
echo "Repositório clonado em /opt/moodle-app."
```

`--depth 1` reduz o tempo de clone ao trazer apenas o commit mais recente da branch.

#### Seção 6 — Geração do arquivo `.env`

**Decisão crítica sobre aspas no heredoc:**

Usar `<<'ENVEOF'` (aspas simples na tag do heredoc) desabilita toda interpolação — as variáveis Terraform `${db_password}` não seriam expandidas. A solução correta é usar o heredoc **sem** aspas na tag, o que permite a interpolação pelo Terraform via `templatefile()`. As aspas simples são colocadas em volta de **cada valor sensível** dentro do arquivo gerado, protegendo os caracteres especiais contra expansão pelo bash quando o arquivo `.env` for lido posteriormente:

```bash
echo "--- Gerando arquivo .env ---"
PUBLIC_DNS=$(curl -s http://169.254.169.254/latest/meta-data/public-hostname)

cat > /opt/moodle-app/docker/.env <<ENVEOF
MOODLE_DATABASE_HOST=${db_address}
MOODLE_DATABASE_PORT_NUMBER=${db_port}
MOODLE_DATABASE_NAME=${db_name}
MOODLE_DATABASE_USER=${db_username}
MOODLE_DATABASE_PASSWORD='${db_password}'
MOODLE_USERNAME=${moodle_username}
MOODLE_PASSWORD='${moodle_password}'
MOODLE_SITE_NAME=${moodle_site_name}
MOODLE_WWWROOT=http://$PUBLIC_DNS
ENVEOF

chmod 600 /opt/moodle-app/docker/.env
echo "Arquivo .env gerado com permissão 600."
```

> **Como funciona a dupla camada de interpolação:**
> 1. O Terraform processa o `templatefile()` e substitui `${db_password}` pelo valor real (ex.: `S3cr3t!@#`).
> 2. O script resultante enviado à EC2 contém literalmente `MOODLE_DATABASE_PASSWORD='S3cr3t!@#'`.
> 3. Quando o Docker Compose lê o `.env`, as aspas simples garantem que `$`, `!` e `\` não sejam interpretados pelo bash.

#### Seção 7 — Aguardar disponibilidade do RDS

```bash
echo "--- Aguardando RDS na porta 5432 ---"
MAX_TRIES=60
WAIT_SECONDS=5
count=0

until bash -c ">/dev/tcp/${db_address}/5432" 2>/dev/null; do
  count=$((count + 1))
  if [ "$count" -ge "$MAX_TRIES" ]; then
    echo "ERRO: RDS não disponível após $((MAX_TRIES * WAIT_SECONDS)) segundos. Abortando."
    exit 1
  fi
  echo "Tentativa $count/$MAX_TRIES — aguardando $WAIT_SECONDS s..."
  sleep $WAIT_SECONDS
done

echo "RDS acessível após $count tentativas."
```

`/dev/tcp/<host>/<port>` é um recurso built-in do bash que testa conectividade TCP sem depender de ferramentas externas como `nc` (que pode não estar instalado no Amazon Linux 2023 por padrão). O timeout total é de 5 minutos (60 × 5 s).

#### Seção 8 — Iniciar Moodle com Docker Compose

```bash
echo "--- Iniciando Moodle ---"
cd /opt/moodle-app/docker
docker compose -f docker-compose.aws.yml up -d --build

if [ $? -ne 0 ]; then
  echo "ERRO: docker compose up falhou."
  exit 1
fi

echo "Moodle iniciado com sucesso."
```

A flag `--build` garante que a imagem seja construída a partir do `Dockerfile` local na primeira execução. A política `restart: unless-stopped` já declarada no `docker-compose.aws.yml` garante a reinicialização automática do contêiner após reboot da EC2 — não é necessário criar um serviço systemd adicional.

#### Seção 9 — Registro do status final

```bash
echo "=== user_data concluído com sucesso: $(date) ==="
```

### 3. `docker/entrypoint.sh` — Ajuste de verificação de exit code

O `entrypoint.sh` atual não captura o código de retorno do instalador PHP, violando o Requisito 4.4. A mudança necessária é capturar explicitamente o exit code e encerrar com falha:

**Bloco atual (problemático):**

```bash
if [ ! -f config.php ]; then
    runuser -u www-data -- php admin/cli/install.php \
        ...
        --non-interactive --agree-license
    chown www-data:www-data config.php
    chmod 640 config.php
fi
```

**Bloco corrigido:**

```bash
if [ ! -f config.php ]; then
    echo "Executando instalador do Moodle..."
    if ! runuser -u www-data -- php admin/cli/install.php \
        --lang=pt_br \
        --wwwroot="${MOODLE_WWWROOT}" \
        --dataroot=/var/moodledata \
        --dbtype=pgsql \
        --dbhost="${MOODLE_DATABASE_HOST}" \
        --dbport="${MOODLE_DATABASE_PORT_NUMBER}" \
        --dbname="${MOODLE_DATABASE_NAME}" \
        --dbuser="${MOODLE_DATABASE_USER}" \
        --dbpass="${MOODLE_DATABASE_PASSWORD}" \
        --fullname="${MOODLE_SITE_NAME}" \
        --shortname=Moodle \
        --adminuser="${MOODLE_USERNAME}" \
        --adminpass="${MOODLE_PASSWORD}" \
        --non-interactive \
        --agree-license; then
        echo "ERRO: Instalação do Moodle falhou (código de retorno: $?). Encerrando." >&2
        exit 1
    fi
    chown www-data:www-data config.php
    chmod 640 config.php
    echo "Instalação concluída com sucesso."
fi
```

> **Decisão de design:** Usar `if ! comando; then` em vez de capturar `$?` explicitamente porque `set -e` pode estar ativo no contexto do contêiner. A abordagem com `if !` é compatível com e sem `set -e`.

### 4. `terraform/main.tf` — Bloco module "compute" a adicionar

```hcl
module "compute" {
  source = "./modules/compute"

  project_name          = var.project_name
  ec2_instance_type     = var.ec2_instance_type
  public_subnet_id      = module.networking.public_subnet_ids[0]
  app_security_group_id = module.networking.app_security_group_id
  db_address            = module.database.db_address
  db_port               = module.database.db_port
  db_name               = module.database.db_name
  db_username           = var.db_username
  db_password           = var.db_password
  moodle_username       = var.moodle_username
  moodle_password       = var.moodle_password
  moodle_site_name      = var.moodle_site_name
  repo_url              = var.repo_url
}
```

Adicionar também os outputs no módulo raiz para expor `public_ip` e `public_dns` ao CI:

```hcl
output "moodle_public_ip" {
  description = "IP público do Moodle"
  value       = module.compute.public_ip
}

output "moodle_public_dns" {
  description = "DNS público do Moodle"
  value       = module.compute.public_dns
}
```

### 5. `.gitattributes` — Regras de fim de linha

```gitattributes
# Garante LF em scripts shell para execução correta no Linux
*.sh        text eol=lf
*.env       text eol=lf
*.yml       text eol=lf
*.yaml      text eol=lf
*.tf        text eol=lf
*.md        text eol=lf
```

A regra `*.sh text eol=lf` abrange tanto `user_data.sh` quanto `entrypoint.sh`. O arquivo deve ficar na raiz do repositório.

---

## Correctness Properties

*Uma propriedade é uma característica ou comportamento que deve ser verdadeiro em todas as execuções válidas de um sistema — essencialmente, uma afirmação formal sobre o que o sistema deve fazer. As propriedades servem como ponte entre especificações legíveis por humanos e garantias de corretude verificáveis automaticamente.*

### Análise de Aplicabilidade de PBT

Este módulo é primariamente Infraestrutura como Código (IaC) e scripts bash. A maior parte dos requisitos se enquadra em verificações de configuração estática (SMOKE) ou comportamento de integração com serviços externos (INTEGRATION). No entanto, foram identificadas quatro propriedades universais testáveis:

1. A **propagação de variáveis para o arquivo `.env`** é uma transformação de dados pura e verificável: para qualquer conjunto de entradas, as saídas devem corresponder às entradas.
2. O **comportamento do loop de espera do RDS** é lógica bash testável isoladamente com mocks de host TCP.
3. O **comportamento do entrypoint.sh ao receber exit code ≠ 0** é lógica bash pura testável sem AWS.
4. Os **outputs Terraform** (`public_ip`, `public_dns`) devem ter formato válido para qualquer instância implantada.

### Property 1: Propagação de variáveis para o arquivo .env

*Para qualquer* conjunto válido de valores de variáveis de banco de dados e Moodle (`db_address`, `db_port`, `db_name`, `db_username`, `db_password`, `moodle_username`, `moodle_password`, `moodle_site_name`) fornecidos ao `templatefile()`, o arquivo `.env` gerado na EC2 deve conter exatamente esses valores associados às chaves correspondentes, sem alteração ou truncamento.

**Validates: Requirements 3.2, 5.2**

### Property 2: Valores sensíveis envolvidos por aspas simples no .env

*Para qualquer* valor de `db_password` ou `moodle_password` que contenha caracteres especiais do shell (`$`, `!`, `\`, `"`, `` ` ``), o arquivo `.env` gerado deve envolver esses valores com aspas simples, de modo que a leitura subsequente pelo Docker Compose não cause expansão incorreta pelo bash.

**Validates: Requirements 3.7, 8.2**

### Property 3: Encerramento do entrypoint com falha ao receber exit code ≠ 0 do instalador PHP

*Para qualquer* execução do `entrypoint.sh` em que o comando `php admin/cli/install.php` retorne um código de saída diferente de zero (simulado via mock), o processo entrypoint deve encerrar com código de saída diferente de zero, sem executar `apache2-foreground` nem deixar um `config.php` parcial em estado inconsistente.

**Validates: Requirements 4.4**

### Property 4: Formato válido dos outputs Terraform

*Para qualquer* instância EC2 implantada com `associate_public_ip_address = true`, o output `public_ip` deve corresponder ao padrão de endereço IPv4 (`^(\d{1,3}\.){3}\d{1,3}$`) e o output `public_dns` deve ser uma string não-vazia. Ambos os outputs devem ser não-nulos após a execução de `terraform apply`.

**Validates: Requirements 6.1, 6.2**

---

## Error Handling

| Ponto de Falha | Comportamento Esperado | Registro |
|---|---|---|
| Falha no `dnf install docker` | `set -euo pipefail` interrompe o script com código ≠ 0 | `/var/log/user-data.log` |
| RDS não acessível em 5 min | Loop esgota 60 tentativas, `exit 1` explícito | `/var/log/user-data.log` |
| `docker compose up` falha | Verificação de `$?` após o comando, `exit 1` | `/var/log/user-data.log` |
| `php install.php` retorna ≠ 0 | `if !` captura a falha, `exit 1`, mensagem em stderr | Logs do contêiner Docker |
| Curl para DNS público falha | `MOODLE_WWWROOT` fica com hostname vazio; Moodle inicia mas instalação pode falhar | `/var/log/user-data.log` |
| Arquivo `.env` já existente | `cat >` sobrescreve o arquivo sem verificação prévia (Requisito 3.5) | — |

### Estratégia de Diagnóstico

Após um deploy com falha, o operador deve:

1. Conectar-se via SSH: `ssh -i <chave.pem> ec2-user@<public_ip>`
2. Verificar o log do user_data: `sudo cat /var/log/user-data.log`
3. Verificar logs do contêiner: `sudo docker logs $(sudo docker ps -aq)`
4. Verificar status do swap: `swapon --show`
5. Verificar conectividade com o RDS: `bash -c ">/dev/tcp/<db_address>/5432" && echo "OK"`

---

## Testing Strategy

### Testes de Configuração Estática (Smoke Tests)

Implementar com `pytest` no diretório `tests/` existente, verificando os arquivos sem executar na AWS:

- Verificar que `terraform/modules/compute/main.tf` contém o bloco `user_data = templatefile(...)`.
- Verificar que `variables.tf` declara `moodle_password` e `db_password` com `sensitive = true`.
- Verificar que `variables.tf` não declara `default` para `moodle_password` e `db_password`.
- Verificar que nenhum arquivo `.tf` ou `.sh` contém literais de senha (padrão: valores do `.env.example`).
- Verificar que `outputs.tf` exporta `public_ip` e `public_dns`.
- Verificar que `.gitattributes` existe e contém a regra `*.sh text eol=lf`.
- Verificar que os arquivos `.sh` não contêm o caractere `\r` (CRLF).
- Verificar que `resource "aws_iam_role"` e `resource "aws_iam_instance_profile"` **não** existem no módulo compute.
- Executar `terraform validate` no diretório `terraform/` e verificar código de saída zero.

### Testes Baseados em Propriedades

Implementar com `hypothesis` (Python) para validar as propriedades universais identificadas:

**Propriedade 1 e 2 — Geração do arquivo `.env`:**

```python
# Feature: compute, Property 1: propagação de variáveis para o arquivo .env
# Feature: compute, Property 2: valores sensíveis envolvidos por aspas simples no .env
@given(
    db_address=st.text(min_size=1),
    db_port=st.integers(min_value=1, max_value=65535),
    db_name=st.text(min_size=1),
    db_username=st.text(min_size=1),
    db_password=st.text(min_size=1, alphabet=st.characters(whitelist_categories=("L","N","P","S"))),
    moodle_password=st.text(min_size=1, alphabet=st.characters(whitelist_categories=("L","N","P","S"))),
    ...
)
def test_env_file_propagation_and_quoting(db_address, db_port, ...):
    env_content = render_env_template(...)  # simula templatefile()
    assert f"MOODLE_DATABASE_HOST={db_address}" in env_content
    assert f"MOODLE_DATABASE_PASSWORD='{db_password}'" in env_content
    assert f"MOODLE_PASSWORD='{moodle_password}'" in env_content
```

Mínimo de 100 iterações por propriedade (configurar via `@settings(max_examples=100)`).

**Propriedade 3 — Comportamento do entrypoint com falha:**

```python
# Feature: compute, Property 3: encerramento do entrypoint com falha ao receber exit code ≠ 0 do instalador PHP
@given(exit_code=st.integers(min_value=1, max_value=255))
def test_entrypoint_fails_on_nonzero_installer_exit(exit_code):
    result = run_entrypoint_with_mock_installer(exit_code=exit_code)
    assert result.returncode != 0
    assert "apache2-foreground" not in result.stdout
```

**Propriedade 4 — Formato dos outputs Terraform:**

```python
# Feature: compute, Property 4: formato válido dos outputs Terraform
@given(...)  # gerar planos Terraform fictícios com diferentes valores de IP
def test_outputs_have_valid_format(plan_output):
    public_ip = extract_output(plan_output, "public_ip")
    public_dns = extract_output(plan_output, "public_dns")
    assert re.match(r'^(\d{1,3}\.){3}\d{1,3}$', public_ip)
    assert len(public_dns) > 0
```

### Testes de Integração

Executar **apenas em ambiente AWS real** com as credenciais do Learner Lab:

- Após `terraform apply`: verificar que `public_ip` e `public_dns` são acessíveis.
- Verificar `systemctl is-active docker` via SSH.
- Verificar `docker compose version` via SSH.
- Verificar `swapon --show` retorna `/swapfile`.
- Verificar `curl -s -o /dev/null -w "%{http_code}" http://<public_dns>/` retorna `200` após a instalação.
- Verificar que `/var/log/user-data.log` contém a mensagem de conclusão.

---

## Considerações de Segurança

### sensitive = true não criptografa o state

A declaração `sensitive = true` em variáveis Terraform apenas suprime a exibição nos logs e planos. Os valores permanecem **em texto plano no Terraform state file**. O operador é responsável por:

- Configurar o backend S3 com SSE-S3 ou SSE-KMS.
- Aplicar bucket policy restringindo `GetObject` apenas a princípios autorizados.
- Habilitar versionamento no bucket de estado para auditoria.

### user_data visível via API AWS

O conteúdo do `user_data` (incluindo senhas interpoladas) é acessível via:

```bash
aws ec2 describe-instance-attribute \
  --instance-id <id> \
  --attribute userData \
  --query 'UserData.Value' --output text | base64 -d
```

O operador deve restringir a política IAM da instância e dos operadores humanos para negar `ec2:DescribeInstanceAttribute` onde não for necessário. Para ambientes de produção, avaliar o uso do AWS Secrets Manager com chamada ao SSM Parameter Store dentro do `user_data` em vez de interpolação direta.

### Arquivo `.env` na EC2

O `chmod 600` garante que apenas o `root` (usuário que executa o `user_data`) leia o arquivo. Os contêineres Docker acessam o arquivo via montagem do `env_file` declarado no `docker-compose.aws.yml`. O volume `moodle_data` persiste o `config.php` entre reinicializações do contêiner, evitando nova instalação.

### Ausência de credenciais no código versionado

Nenhum arquivo versionado deve conter:
- Senhas ou tokens reais.
- Valores `default` em variáveis `sensitive = true`.
- Qualquer bloco `resource "aws_iam_role"`, `resource "aws_iam_instance_profile"`, `resource "aws_route53_*"`, `resource "aws_acm_*"` ou `resource "aws_cloudfront_*"` no módulo compute.
