# Requirements Document

## Introduction

Este documento descreve os requisitos funcionais e não-funcionais para completar o módulo Terraform `compute` do projeto Moodle na AWS. O módulo é responsável por provisionar uma instância EC2 com Amazon Linux 2023, instalar o Docker Engine e o Docker Compose v2 via `user_data.sh`, implantar o Moodle 4.1 em contêiner conectado ao RDS PostgreSQL 15 (módulo `database`) e expor os dados de acesso como outputs Terraform. O módulo deve integrar-se aos módulos `networking` e `database` já existentes, respeitando as restrições do AWS Academy Learner Lab (sem criação de recursos IAM, sem Route 53, ACM ou CloudFront).

---

## Glossary

- **EC2**: Instância de computação virtual AWS (`aws_instance`) que executa o Moodle em contêiner Docker.
- **Módulo_Compute**: Módulo Terraform em `terraform/modules/compute/` responsável por declarar os recursos de computação.
- **Módulo_Networking**: Módulo Terraform em `terraform/modules/networking/` que fornece `public_subnet_id` e `app_security_group_id` ao Módulo_Compute.
- **Módulo_Database**: Módulo Terraform em `terraform/modules/database/` que fornece `db_address`, `db_port` e `db_name` ao Módulo_Compute.
- **User_Data**: Script bash (`user_data.sh`) executado pela EC2 no primeiro boot para instalar dependências e iniciar o Moodle.
- **Docker_Engine**: Mecanismo de execução de contêineres instalado na EC2 via `user_data.sh` a partir do repositório oficial da Amazon.
- **Docker_Compose**: Plugin `docker compose` (v2) instalado na EC2 para orquestrar os contêineres do Moodle.
- **Moodle**: Aplicação LMS implantada em contêiner a partir do `docker-compose.aws.yml` e do `Dockerfile` do projeto.
- **LabInstanceProfile**: Instance profile IAM pré-existente no AWS Academy Learner Lab, referenciado via `data "aws_iam_instance_profile"` sem criação de novo recurso IAM.
- **RDS**: Instância de banco de dados PostgreSQL 15 gerenciada pelo Módulo_Database, acessível apenas pela subnet privada da VPC.
- **AMI**: Amazon Machine Image do Amazon Linux 2023 obtida dinamicamente via `data "aws_ami"`.
- **Outputs_Terraform**: Valores exportados pelo Módulo_Compute (`public_ip`, `public_dns`) consumidos pelo módulo raiz.
- **Swap**: Arquivo de paginação criado na EC2 para ampliar a memória virtual disponível, reduzindo o risco de OOM (Out-of-Memory) durante operações de alta demanda como build de imagens Docker.
- **LF**: Caractere de quebra de linha Unix (`\n`), oposto ao CRLF do Windows (`\r\n`); obrigatório em scripts shell para funcionamento correto no Linux.

---

## Requirements

### Requisito 1: Instância EC2 com configuração mínima do Learner Lab

**User Story:** Como aluno do AWS Academy, quero provisionar uma instância EC2 t3.micro com Amazon Linux 2023, usando o LabInstanceProfile existente, para que o Moodle rode na AWS sem violar as restrições de IAM do Learner Lab.

#### Critérios de Aceitação

1. THE Módulo_Compute SHALL declarar um recurso `aws_instance` do tipo `t3.micro` na região `us-east-1`.
2. THE Módulo_Compute SHALL obter a AMI do Amazon Linux 2023 dinamicamente via `data "aws_ami"` com filtros `al2023-ami-2023.*-kernel-*-x86_64`, `hvm` e `x86_64`.
3. THE Módulo_Compute SHALL referenciar o LabInstanceProfile via `data "aws_iam_instance_profile"` com `name = "LabInstanceProfile"` sem declarar nenhum bloco `resource "aws_iam_role"` ou `resource "aws_iam_instance_profile"`.
4. THE Módulo_Compute SHALL associar a EC2 à subnet pública fornecida pela variável `public_subnet_id` (oriunda do Módulo_Networking).
5. THE Módulo_Compute SHALL associar a EC2 ao Security Group fornecido pela variável `app_security_group_id` (oriundo do Módulo_Networking) e SHALL atribuir IP público automático à instância.
6. THE Módulo_Compute SHALL configurar o volume raiz com `volume_size = 20`, `volume_type = "gp3"`, `encrypted = true` e `delete_on_termination = true`.

---

### Requisito 2: Script user_data.sh — instalação do Docker Engine e Docker Compose v2

**User Story:** Como operador de infraestrutura, quero um script `user_data.sh` que instale o Docker Engine e o Docker Compose v2 no primeiro boot da EC2, para que o ambiente de contêineres esteja disponível sem intervenção manual.

#### Critérios de Aceitação

1. WHEN a EC2 é iniciada pelo primeiro boot, THE User_Data SHALL instalar o Docker Engine via `dnf install -y docker` a partir dos repositórios do Amazon Linux 2023.
2. WHEN o Docker Engine é instalado, THE User_Data SHALL habilitar e iniciar o serviço Docker via `systemctl enable --now docker`.
3. THE User_Data SHALL instalar o Docker Compose v2 como plugin oficial, disponível como `docker compose` (sem hífen), na EC2.
4. WHEN o Docker Compose é instalado, THE User_Data SHALL executar os comandos `docker` e `docker compose` diretamente como `root`, dispensando a adição do `ec2-user` ao grupo `docker`; WHERE a adição ao grupo for mantida por outro motivo operacional, THE User_Data SHALL documentar no próprio script o risco de escalação de privilégios que essa permissão representa.
5. IF a instalação do Docker Engine falhar, THEN THE User_Data SHALL registrar a mensagem de erro no log do sistema e interromper a execução do script com código de saída diferente de zero.
6. THE User_Data SHALL criar um arquivo de swap de 2 GB (via `fallocate` ou `dd`) e ativá-lo permanentemente no boot da EC2 para reduzir o risco de OOM durante o build da imagem Docker e a instalação do Moodle.
7. THE User_Data SHALL usar quebras de linha LF (Unix) em todo o seu conteúdo; THE Módulo_Compute SHALL garantir que o repositório contenha um arquivo `.gitattributes` configurando `user_data.sh` e `entrypoint.sh` com `text eol=lf` para evitar conversão automática para CRLF.

---

### Requisito 3: Obtenção dos arquivos Docker e configuração das variáveis de ambiente

**User Story:** Como operador de infraestrutura, quero que o `user_data.sh` obtenha os arquivos Docker do repositório do projeto e configure as variáveis de ambiente na EC2, para que o Moodle seja implantado com as configurações corretas do banco de dados RDS.

#### Critérios de Aceitação

1. WHEN o Docker Engine está instalado, THE User_Data SHALL clonar os arquivos do projeto a partir da branch `feature/terraform-aws` do repositório (incluindo `docker-compose.aws.yml`, `Dockerfile` e `entrypoint.sh`) para um diretório de trabalho na EC2.
2. THE User_Data SHALL criar o arquivo `.env` no diretório de trabalho dos arquivos Docker contendo os valores das variáveis `MOODLE_DATABASE_HOST`, `MOODLE_DATABASE_PORT_NUMBER`, `MOODLE_DATABASE_NAME`, `MOODLE_DATABASE_USER`, `MOODLE_DATABASE_PASSWORD`, `MOODLE_USERNAME`, `MOODLE_PASSWORD`, `MOODLE_SITE_NAME` e `MOODLE_WWWROOT`; `MOODLE_PASSWORD` SHALL ser fornecida exclusivamente via variável Terraform marcada com `sensitive = true`, sem valor padrão fixo declarado no código.
3. THE User_Data SHALL definir `MOODLE_DATABASE_HOST` com o endereço do RDS fornecido pela variável Terraform `db_address` (oriunda do Módulo_Database).
4. THE User_Data SHALL definir `MOODLE_WWWROOT` com o DNS público da EC2 no formato `http://<DNS_PÚBLICO>`.
5. IF o arquivo `.env` já existir no diretório de trabalho, THEN THE User_Data SHALL sobrescrever o arquivo com os valores atuais das variáveis Terraform.
6. THE User_Data SHALL garantir que o arquivo `.env` tenha permissão de leitura restrita ao proprietário (`chmod 600`) para evitar exposição de credenciais.
7. WHEN o arquivo `.env` é gerado, THE User_Data SHALL envolver cada valor de variável sensível com aspas simples (ou mecanismo equivalente que impeça interpolação pelo shell) para preservar caracteres especiais como `$`, `!` e `\` sem substituição incorreta.

---

### Requisito 4: Inicialização automática do Moodle no boot

**User Story:** Como operador de infraestrutura, quero que o Moodle inicie automaticamente quando a EC2 for ligada, para que o serviço fique disponível sem intervenção manual após reboot.

#### Critérios de Aceitação

1. WHEN o arquivo `.env` está configurado, THE User_Data SHALL aguardar o RDS estar acessível na porta `5432` via loop de tentativas com timeout configurável (padrão: 5 minutos) antes de executar o `docker compose up`; IF o RDS não estiver disponível após o timeout, THEN THE User_Data SHALL registrar o erro em `/var/log/user-data.log` e encerrar o script com código de saída diferente de zero.
2. WHEN o RDS está acessível, THE User_Data SHALL executar `docker compose -f docker-compose.aws.yml up -d --build` para construir a imagem e iniciar o Moodle em modo desconectado.
3. THE Módulo_Compute SHALL configurar um mecanismo de reinicialização automática do Moodle (via `restart: unless-stopped` no `docker-compose.aws.yml` ou via serviço systemd) para que o contêiner seja retomado após reboot da EC2.
4. WHEN o contêiner Moodle é iniciado, THE Moodle SHALL executar o `entrypoint.sh` existente em `docker/entrypoint.sh`, que realiza a instalação via `php admin/cli/install.php` apenas se `config.php` não existir; após a execução do instalador, THE entrypoint.sh SHALL verificar o código de retorno do `php admin/cli/install.php` e, IF o código de retorno for diferente de zero, SHALL registrar o erro e encerrar o processo com falha, em vez de assumir sucesso pela simples presença do arquivo `config.php`.
5. WHEN a EC2 termina o boot, THE User_Data SHALL registrar no log do sistema (`/var/log/user-data.log`) o status final da execução do `docker compose up`.
6. IF o `docker compose up` falhar, THEN THE User_Data SHALL registrar a saída de erro em `/var/log/user-data.log` para facilitar o diagnóstico.

---

### Requisito 5: Conexão com o RDS PostgreSQL 15

**User Story:** Como desenvolvedor, quero que o Moodle na EC2 conecte-se ao RDS PostgreSQL 15 provisionado pelo módulo `database`, para que os dados do LMS sejam persistidos em banco de dados gerenciado.

#### Critérios de Aceitação

1. THE Módulo_Compute SHALL aceitar as variáveis `db_address`, `db_port`, `db_name`, `db_username` e `db_password` para configurar a conexão com o RDS.
2. THE User_Data SHALL propagar os valores de `db_address`, `db_port`, `db_name`, `db_username` e `db_password` para as variáveis de ambiente `MOODLE_DATABASE_HOST`, `MOODLE_DATABASE_PORT_NUMBER`, `MOODLE_DATABASE_NAME`, `MOODLE_DATABASE_USER` e `MOODLE_DATABASE_PASSWORD` no arquivo `.env`.
3. WHILE a EC2 está em execução, THE Moodle SHALL comunicar-se com o RDS exclusivamente pela porta `5432` via rede privada da VPC, sem tráfego pela internet.
4. THE Módulo_Compute SHALL passar a variável `db_password` como `sensitive = true` no arquivo `variables.tf` para evitar exposição nos logs do Terraform.

---

### Requisito 6: Outputs do módulo compute

**User Story:** Como operador de infraestrutura, quero que o módulo compute exporte o IP público e o DNS público da EC2, para que o módulo raiz Terraform e o script `health-check.sh` consigam acessar o endereço do Moodle após o deploy.

#### Critérios de Aceitação

1. THE Módulo_Compute SHALL exportar o output `public_ip` com o valor de `aws_instance.main.public_ip` e descrição em português.
2. THE Módulo_Compute SHALL exportar o output `public_dns` com o valor de `aws_instance.main.public_dns` e descrição em português.
3. WHEN o módulo raiz referencia o Módulo_Compute, THE Módulo_Compute SHALL disponibilizar `public_ip` e `public_dns` para uso em outputs do módulo raiz ou no `terraform-plan.yml` do CI.

---

### Requisito 7: Integração com módulo raiz (main.tf)

**User Story:** Como desenvolvedor de infraestrutura, quero que o módulo raiz `terraform/main.tf` instancie o Módulo_Compute passando as saídas dos módulos `networking` e `database`, para que a infraestrutura seja provisionada como um conjunto coeso.

#### Critérios de Aceitação

1. THE Módulo_Compute SHALL ser declarado no arquivo `terraform/main.tf` como bloco `module "compute"` com `source = "./modules/compute"`.
2. THE Módulo_Compute SHALL receber `public_subnet_id` a partir de `module.networking.public_subnet_ids[0]`.
3. THE Módulo_Compute SHALL receber `app_security_group_id` a partir de `module.networking.app_security_group_id`.
4. THE Módulo_Compute SHALL receber `db_address` a partir de `module.database.db_address`.
5. THE Módulo_Compute SHALL receber `db_port` a partir de `module.database.db_port`.
6. WHEN `terraform validate` é executado no diretório `terraform/`, THE Módulo_Compute SHALL passar a validação sem erros.

---

### Requisito 8: Segurança e ausência de credenciais no código

**User Story:** Como responsável pela segurança do projeto, quero garantir que nenhuma credencial real seja incluída no código Terraform ou no `user_data.sh`, para que o repositório possa ser versionado sem risco de exposição de dados sensíveis.

#### Critérios de Aceitação

1. THE Módulo_Compute SHALL declarar `db_password` e `moodle_password` com `sensitive = true` no `variables.tf` para que o Terraform omita os valores nos planos e logs; THE Módulo_Compute SHALL reconhecer que `sensitive = true` não criptografa o Terraform state file, e que os valores permanecem em texto plano no estado — o operador É RESPONSÁVEL por proteger o acesso ao backend de estado (ex.: S3 com criptografia e política de acesso restrita) e à API AWS.
2. THE User_Data SHALL receber `db_password` e `moodle_password` exclusivamente via interpolação de variáveis Terraform (`templatefile` ou heredoc `<<-EOF ... EOF` com `${var.db_password}`), sem valores literais de senha no arquivo `user_data.sh`; THE Módulo_Compute SHALL reconhecer que o `user_data` é acessível via console AWS e API EC2 — portanto senhas NÃO SHALL ser passadas via `user_data` em texto plano sempre que houver alternativa (ex.: AWS Secrets Manager), e o operador SHALL restringir o acesso à API EC2 a princípios autorizados.
3. THE Módulo_Compute SHALL NÃO conter valores literais de senha, chave de acesso AWS ou token nos arquivos `main.tf`, `variables.tf`, `outputs.tf` e `user_data.sh`; nenhuma variável sensível (`db_password`, `moodle_password`) SHALL ter valor padrão (`default`) declarado no `variables.tf`.
4. WHERE o arquivo `.env` é gerado na EC2 pelo `user_data.sh`, THE User_Data SHALL aplicar `chmod 600` ao arquivo para restringir a leitura ao proprietário do processo.
5. THE Módulo_Compute SHALL NÃO declarar nenhum bloco `resource "aws_iam_role"`, `resource "aws_iam_instance_profile"`, `resource "aws_route53_*"`, `resource "aws_acm_*"` ou `resource "aws_cloudfront_*"`.
