# Implementation Plan: Módulo Compute (Moodle na AWS)

## Overview

Este plano converte o design do módulo Terraform `compute` em uma sequência de tarefas de codificação atômicas e ordenadas por dependência. O objetivo é provisionar uma instância EC2 com Amazon Linux 2023, instalar Docker Engine e Docker Compose v2 via `user_data.sh`, implantar o Moodle 4.1 em contêiner conectado ao RDS PostgreSQL 15 e expor os outputs necessários ao módulo raiz.

Todos os arquivos listados abaixo já têm seu contexto documentado no `design.md`. Consulte-o durante a implementação para detalhes de cada bloco de código.

## Tasks

- [x] 1. Adicionar variáveis novas ao módulo compute (`variables.tf`)
  - Acrescentar ao arquivo `terraform/modules/compute/variables.tf` as quatro variáveis que ainda não existem: `moodle_username` (string, default `"admin"`), `moodle_password` (string, `sensitive = true`, sem `default`), `moodle_site_name` (string, default `"Moodle Challenge"`) e `repo_url` (string, sem `default`).
  - As variáveis sensíveis não devem ter valor `default` declarado.
  - _Requisitos: 3.2, 8.1, 8.3_

- [x] 2. Espelhar as variáveis novas no módulo raiz (`variables.tf`)
  - Acrescentar ao arquivo `terraform/variables.tf` as mesmas quatro variáveis (`moodle_username`, `moodle_password`, `moodle_site_name`, `repo_url`) com as mesmas restrições de `sensitive` e ausência de `default` para variáveis sensíveis.
  - _Requisitos: 7.1, 8.1_

- [x] 3. Criar `outputs.tf` do módulo compute
  - Criar o arquivo `terraform/modules/compute/outputs.tf` do zero com dois outputs: `public_ip` (valor `aws_instance.main.public_ip`) e `public_dns` (valor `aws_instance.main.public_dns`), ambos com `description` em português.
  - _Requisitos: 6.1, 6.2, 6.3_

- [x] 4. Criar `user_data.sh` completo
  - Criar o arquivo `terraform/modules/compute/user_data.sh` do zero implementando as 9 seções descritas no design:
    - **Seção 1:** cabeçalho com `#!/bin/bash`, `set -euo pipefail` e redirecionamento de stdout/stderr para `/var/log/user-data.log`.
    - **Seção 2:** criação e ativação de swap de 2 GB via `fallocate`, `mkswap`, `swapon` e entrada em `/etc/fstab`.
    - **Seção 3:** instalação do Docker Engine via `dnf install -y docker` e habilitação do serviço com `systemctl enable --now docker`.
    - **Seção 4:** instalação do Docker Compose v2 via `dnf install -y docker-compose-plugin` e verificação com `docker compose version`.
    - **Seção 5:** clone do repositório com `git clone --branch feature/terraform-aws --depth 1 ${repo_url} /opt/moodle-app`.
    - **Seção 6:** geração do arquivo `.env` em `/opt/moodle-app/docker/.env` via heredoc (sem aspas na tag para permitir interpolação pelo Terraform), com aspas simples envolvendo `${db_password}` e `${moodle_password}`, resolução de `MOODLE_WWWROOT` via IMDSv1 (`curl -s http://169.254.169.254/latest/meta-data/public-hostname`) e aplicação de `chmod 600`.
    - **Seção 7:** loop de espera pelo RDS na porta `5432` via `/dev/tcp/${db_address}/5432`, com 60 tentativas de 5 s e `exit 1` após timeout.
    - **Seção 8:** execução de `docker compose -f docker-compose.aws.yml up -d --build` com verificação de `$?` e `exit 1` em caso de falha.
    - **Seção 9:** registro da mensagem de conclusão com timestamp em `/var/log/user-data.log`.
  - _Requisitos: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 2.7, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 4.1, 4.2, 4.5, 4.6, 5.2_

- [x] 5. Adicionar `user_data` ao `aws_instance` no `main.tf` do módulo compute
  - Modificar `terraform/modules/compute/main.tf` adicionando ao recurso `aws_instance.main` existente o atributo `user_data = templatefile("${path.module}/user_data.sh", { ... })` com as 9 variáveis mapeadas (`db_address`, `db_port`, `db_name`, `db_username`, `db_password`, `moodle_username`, `moodle_password`, `moodle_site_name`, `repo_url`) e o atributo `user_data_replace_on_change = false`.
  - Nenhum outro trecho do recurso existente deve ser alterado.
  - _Requisitos: 1.1, 2.1, 5.1_

- [x] 6. Adicionar bloco `module "compute"` e outputs raiz ao `main.tf` raiz
  - Modificar `terraform/main.tf` acrescentando o bloco `module "compute"` com `source = "./modules/compute"` e todos os argumentos conforme o design (incluindo `public_subnet_id = module.networking.public_subnet_ids[0]`, `app_security_group_id = module.networking.app_security_group_id`, `db_address = module.database.db_address`, `db_port = module.database.db_port`, `db_name = module.database.db_name`).
  - Acrescentar também os outputs raiz `moodle_public_ip` e `moodle_public_dns` referenciando `module.compute.public_ip` e `module.compute.public_dns`.
  - _Requisitos: 7.1, 7.2, 7.3, 7.4, 7.5, 7.6_

- [x] 7. Checkpoint — verificar consistência dos arquivos Terraform
  - Garantir que todos os testes passam e que `terraform validate` retorna código de saída zero. Caso surjam dúvidas sobre dependências entre módulos, consultar o usuário antes de prosseguir.

- [x] 8. Corrigir verificação de exit code no `entrypoint.sh`
  - Modificar `docker/entrypoint.sh` substituindo o bloco de execução do instalador PHP pela versão com `if ! runuser -u www-data -- php admin/cli/install.php ... ; then ... exit 1; fi`, garantindo que qualquer exit code diferente de zero encerre o processo com falha antes de executar `apache2-foreground`.
  - Manter todos os argumentos existentes do instalador sem alteração.
  - _Requisitos: 4.4_
  - [ ]* 8.1 Escrever teste de propriedade para verificação de exit code do entrypoint (Property 3)
    - **Property 3: Encerramento do entrypoint com falha ao receber exit code ≠ 0 do instalador PHP**
    - Implementar em `tests/test_compute_properties.py` usando `hypothesis` com `@given(exit_code=st.integers(min_value=1, max_value=255))`.
    - O teste deve simular a execução do `entrypoint.sh` com um mock do instalador PHP que retorna o exit code gerado, e verificar que o processo encerra com código diferente de zero sem executar `apache2-foreground`.
    - **Valida: Requisito 4.4**

- [x] 9. Criar arquivo `.gitattributes` na raiz do repositório
  - Criar o arquivo `.gitattributes` na raiz do repositório (`c:\Users\pedro\implement_Moodle\.gitattributes`) com as regras: `*.sh text eol=lf`, `*.env text eol=lf`, `*.yml text eol=lf`, `*.yaml text eol=lf`, `*.tf text eol=lf`, `*.md text eol=lf`.
  - _Requisitos: 2.7_

- [x] 10. Implementar smoke tests e testes de propriedades
  - [x] 10.1 Implementar smoke tests estáticos em `tests/test_compute_smoke.py`
    - Verificar que `terraform/modules/compute/variables.tf` declara `moodle_password` e `db_password` com `sensitive = true`.
    - Verificar que nenhuma das variáveis sensíveis possui `default` declarado.
    - Verificar que `terraform/modules/compute/outputs.tf` exporta `public_ip` e `public_dns`.
    - Verificar que `terraform/modules/compute/main.tf` contém o bloco `user_data = templatefile(`.
    - Verificar que nenhum arquivo `.tf` ou `.sh` contém literais de senha (padrão: valores do `.env.example`).
    - Verificar que `terraform/modules/compute/main.tf` não contém `resource "aws_iam_role"` nem `resource "aws_iam_instance_profile"`.
    - Verificar que `.gitattributes` existe e contém a regra `*.sh text eol=lf`.
    - Verificar que os arquivos `.sh` não contêm o caractere `\r` (CRLF).
    - _Requisitos: 1.3, 2.7, 6.1, 6.2, 8.1, 8.3, 8.5_
  - [ ]* 10.2 Escrever teste de propriedade para propagação de variáveis no arquivo `.env` (Property 1)
    - **Property 1: Propagação de variáveis para o arquivo `.env`**
    - Implementar em `tests/test_compute_properties.py` usando `hypothesis` com `@given(...)` sobre combinações de `db_address`, `db_port`, `db_name`, `db_username`, `db_password`, `moodle_username`, `moodle_password`, `moodle_site_name`.
    - O teste deve renderizar o template do `.env` (função Python que simula `templatefile()`) e verificar que cada chave contém o valor correspondente sem alteração ou truncamento.
    - **Valida: Requisitos 3.2, 5.2**
  - [ ]* 10.3 Escrever teste de propriedade para aspas simples em valores sensíveis (Property 2)
    - **Property 2: Valores sensíveis envolvidos por aspas simples no `.env`**
    - Implementar em `tests/test_compute_properties.py` usando `hypothesis` com `@given(...)` sobre strings de senha contendo caracteres especiais do shell (`$`, `!`, `\`, `"`, `` ` ``).
    - O teste deve verificar que o valor gerado para `MOODLE_DATABASE_PASSWORD` e `MOODLE_PASSWORD` no `.env` está envolvido por aspas simples.
    - **Valida: Requisitos 3.7, 8.2**
  - [ ]* 10.4 Escrever teste de propriedade para formato dos outputs Terraform (Property 4)
    - **Property 4: Formato válido dos outputs Terraform**
    - Implementar em `tests/test_compute_properties.py` usando `hypothesis` com `@given(...)` sobre planos Terraform fictícios.
    - O teste deve verificar que `public_ip` corresponde ao padrão `^(\d{1,3}\.){3}\d{1,3}$` e que `public_dns` é uma string não-vazia.
    - **Valida: Requisitos 6.1, 6.2**

- [x] 11. Checkpoint final — garantir que todos os testes passam
  - Garantir que todos os testes passam, que `terraform validate` retorna código zero e que nenhum arquivo `.sh` contém CRLF. Caso surjam dúvidas, consultar o usuário antes de encerrar.

## Notes

- Tarefas marcadas com `*` são opcionais e podem ser ignoradas para uma entrega MVP mais rápida.
- Cada tarefa referencia os requisitos do `requirements.md` para rastreabilidade.
- Consulte o `design.md` para os blocos de código exatos de cada seção — especialmente o heredoc da Seção 6 do `user_data.sh`, onde a ausência de aspas na tag do heredoc é intencional.
- O atributo `user_data_replace_on_change = false` na Tarefa 5 impede a substituição acidental da instância EC2 ao alterar variáveis após o deploy inicial.
- Os valores de `db_password` e `moodle_password` nunca devem ser declarados com `default` no código versionado.
- O `sensitive = true` não criptografa o Terraform state file — proteja o backend S3 com SSE e política de acesso restrita.

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1", "2", "3"] },
    { "id": 1, "tasks": ["4"] },
    { "id": 2, "tasks": ["5"] },
    { "id": 3, "tasks": ["6"] },
    { "id": 4, "tasks": ["7"] },
    { "id": 5, "tasks": ["9"] },
    { "id": 6, "tasks": ["8.1", "10.1"] },
    { "id": 7, "tasks": ["10.2", "10.3", "10.4"] },
    { "id": 8, "tasks": ["11"] }
  ]
}
```

## Registro de implementação

- Task 1 executada com auxílio do Kiro.
- Demais tarefas obrigatórias implementadas manualmente
  com auxílio do ChatGPT.
- Entrypoint utiliza set -e e marcador de instalação
  para evitar instalações inconsistentes.
- Terraform fmt, validate e plan executados com sucesso.
- Suite de testes automatizados: 73 testes aprovados.
- Testes de propriedades opcionais não executados.
- Instalação automática e reinicialização testadas localmente.
- Autenticação inicial apresentou falha intermitente.
- Implantação real na AWS ainda não validada.
