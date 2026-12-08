
# Moodle Docker AWS Challenge

Projeto desenvolvido para a prova prática do segundo bimestre da disciplina de DevOps.

O objetivo é executar o Moodle localmente com Docker e automatizar sua implantação na AWS utilizando Terraform, GitHub Actions e Kiro.

## Pré-requisitos

- Docker Engine 24+ ou Docker Desktop com Docker Compose v2.
- Terraform 1.5+.
- AWS CLI 2.x.
- Git.
- Python 3.8+.
- Conta AWS Academy Learner Lab.

## Ambiente Docker Local

Entre na pasta do Docker:

```bash
cd docker
```

Crie o arquivo de configuração no Windows:

```powershell
Copy-Item .env.example .env
```

No Linux, utilize:

```bash
cp .env.example .env
```

Configure as variáveis do arquivo `.env` com senhas fortes. As variáveis `POSTGRES_PASSWORD` e `MOODLE_DATABASE_PASSWORD` devem possuir o mesmo valor.

Inicie os containers:

```bash
docker compose up -d --build
docker compose ps
```

Acesse o Moodle em:

http://localhost:8080

Na primeira execução, conclua a configuração pela interface web.

Para encerrar o ambiente local:

```bash
docker compose down
```

## Infraestrutura AWS com Terraform

A infraestrutura utiliza a região `us-east-1` e está organizada em três módulos:

| Módulo | Recursos |
|---|---|
| Networking | VPC, duas sub-redes públicas, duas privadas, Internet Gateway, Route Tables e Security Groups |
| Compute | EC2 t3.micro, Amazon Linux 2023, LabInstanceProfile e user_data.sh |
| Database | RDS PostgreSQL 15, db.t3.micro, armazenamento de 20 GB e acesso privado |

O script `user_data.sh` instala o Docker, configura o ambiente e realiza automaticamente a instalação do Moodle na EC2.

### Diagrama da arquitetura

![Arquitetura AWS](docs/img/architecture-design.png)

[Documentação completa da arquitetura](docs/architecture-design.md)

## Implantação na AWS

Inicie o AWS Academy Learner Lab e configure as credenciais temporárias conforme o [guia de configuração](docs/aws-learn-lab-setup.md).

Valide as credenciais:

```bash
aws sts get-caller-identity
```

A partir da raiz do projeto, entre na pasta Terraform:

```bash
cd terraform
```

Crie o arquivo `terraform.tfvars` com as seguintes variáveis:

```hcl
db_password      = "SUBSTITUIR_POR_SENHA_FORTE"
moodle_password  = "SUBSTITUIR_POR_SENHA_FORTE"
ssh_allowed_cidr = "SEU_IP_PUBLICO/32"
repo_url         = "https://github.com/pedrozk123/implement_Moodle.git"
```

Substitua os valores ilustrativos por valores válidos. Não envie esse arquivo ao GitHub.

Execute:

```bash
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan
terraform apply
```

Revise o planejamento antes de confirmar a criação dos recursos.

### Acesso ao Moodle na AWS

Obtenha a URL pública utilizando:

```bash
terraform output -raw moodle_url
```

Abra o endereço retornado no navegador. A instalação automática pode levar alguns minutos após a criação da infraestrutura.

O Moodle foi implantado e validado com sucesso na AWS.

![Moodle na AWS](screenshots/moodle%20rodando%20aws.png)

### Remoção da infraestrutura

Após finalizar os testes, execute:

```bash
terraform destroy
terraform state list
```

Confirme a remoção dos recursos no console AWS e encerre o Learner Lab.

A infraestrutura deste projeto foi removida intencionalmente após a validação para preservar os créditos do AWS Academy. Por esse motivo, a URL utilizada durante os testes não está mais disponível.

## CI/CD

O projeto utiliza GitHub Actions para automatizar as validações.

- Docker Lint: análise do Dockerfile e configuração Docker Compose.
- Terraform Validate: validação estática do Terraform.
- Terraform Plan: planejamento automático e publicação do resultado no Pull Request.
- Health Check: verificação manual da disponibilidade do Moodle.

O Terraform Plan utiliza os seguintes GitHub Secrets:

- AWS_ACCESS_KEY_ID
- AWS_SECRET_ACCESS_KEY
- AWS_SESSION_TOKEN
- TF_VAR_DB_PASSWORD
- TF_VAR_MOODLE_PASSWORD

As credenciais AWS são temporárias e devem ser atualizadas quando expirarem.

O Docker Lint permite avisos não bloqueantes do Hadolint.

## Utilização do Kiro

Foi criada uma Spec para o módulo Compute, contendo Requirements, Design e Tasks.

Também foi executado o workflow `investigate` para revisar a infraestrutura, os pipelines e as práticas de segurança.

O desenvolvimento contou com apoio do Kiro e do ChatGPT, além de implementação manual, revisão e testes.

- [Kiro Spec](.kiro/specs/compute/)
- [Evidência do Kiro Workflow](screenshots/kiro%20workflow%20concluido.png)

## Segurança

- RDS sem acesso público.
- SSH restrito ao IP autorizado.
- Acesso ao PostgreSQL restrito ao Security Group da aplicação.
- Variáveis sensíveis no Terraform.
- Credenciais armazenadas em GitHub Secrets.
- Arquivos sensíveis protegidos pelo .gitignore.
- Utilização do LabInstanceProfile existente.

A infraestrutura é destinada à demonstração acadêmica e necessita de melhorias adicionais de segurança para utilização em produção.

## Testes automatizados

Instale as dependências:

```bash
pip install pytest hypothesis pyyaml
```

Na raiz do projeto, execute:

```bash
python -m pytest tests/ -v
```

Resultado obtido: 73 testes aprovados.

## Evidências

Todas as capturas de tela estão disponíveis na pasta [screenshots](screenshots/).

## Documentação

- [Desafio](CHALLENGE.md)
- [Arquitetura](docs/architecture-design.md)
- [Guia do Terraform](docs/terraform-guide.md)
- [Boas práticas de segurança](docs/security-practices.md)

## Créditos

Projeto desenvolvido para fins acadêmicos a partir do template original:

https://github.com/AleTavares/implement_Moodle

Licença disponível em [LICENSE](LICENSE).
