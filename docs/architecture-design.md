# Design de Arquitetura — Moodle Docker AWS

## Visão Geral

Este projeto tem como objetivo implementar uma infraestrutura em nuvem para execução do Moodle, utilizando serviços da Amazon Web Services (AWS), containerização com Docker e infraestrutura como código (IaC) com Terraform. A solução foi desenvolvida considerando os requisitos da avaliação prática da disciplina de DevOps e as características do ambiente AWS Academy Learner Lab.

A infraestrutura definida no Terraform é composta por uma Virtual Private Cloud (VPC), duas subnets públicas, duas subnets privadas, um Internet Gateway, tabelas de roteamento, Security Groups, uma instância EC2 e uma instância RDS PostgreSQL 15. Os recursos foram organizados em três módulos independentes: networking, compute e database.

O Moodle é executado em um container Docker na instância EC2. O script user_data.sh automatiza a instalação do Docker Engine e do Docker Compose, a clonagem do repositório, a configuração das variáveis de ambiente e a inicialização da aplicação. A comunicação com o banco de dados ocorre pela rede privada da VPC.

As principais decisões de arquitetura priorizam segurança, automação, modularidade, controle de custos e compatibilidade com o ambiente acadêmico. A configuração foi validada com Terraform fmt, validate e plan, além de uma suíte de 73 testes automatizados aprovados. A implantação efetiva na AWS ainda está pendente de validação.

## Diagrama de Arquitetura

![Diagrama da arquitetura Moodle AWS](img/architecture-design.png)

O fluxo de comunicação inicia-se com o acesso do usuário pela Internet, passando pelo Internet Gateway e chegando à instância EC2 por meio da porta HTTP 80. A aplicação Moodle comunica-se com o RDS PostgreSQL pela porta TCP 5432, utilizando a rede privada da VPC.

A infraestrutura possui subnets distribuídas em duas zonas de disponibilidade. Entretanto, a EC2 e o RDS são configurados como instâncias únicas, não caracterizando uma arquitetura de alta disponibilidade.

## Decisões de Design

| Componente | Escolha | Justificativa |
|---|---|---|
| Tipo de instância EC2 | t3.micro | Atende ao requisito da avaliação e reduz o consumo de recursos do ambiente acadêmico. |
| Engine do banco de dados | RDS PostgreSQL 15 | Mantém a compatibilidade com o PostgreSQL utilizado no ambiente Docker local. |
| Classe da instância RDS | db.t3.micro | Adequada para uma carga acadêmica reduzida, priorizando economia. |
| AMI da EC2 | Amazon Linux 2023 | Distribuição compatível com a AWS e com instalação de pacotes por meio do gerenciador dnf. |
| Topologia de rede | 2 subnets públicas e 2 privadas | Permite acesso externo à aplicação e isolamento do banco de dados, atendendo aos requisitos de distribuição entre duas AZs. |
| Acesso IAM na EC2 | LabInstanceProfile associado à LabRole | Utiliza as permissões existentes no AWS Academy, sem criar novos usuários ou papéis IAM. |
| Containerização | Docker e Docker Compose v2 | Padroniza o ambiente da aplicação e facilita sua implantação. |
| Infraestrutura como código | Terraform | Permite provisionamento reproduzível, versionamento e validação da infraestrutura. |
| Organização do Terraform | Módulos networking, compute e database | Separa responsabilidades e facilita manutenção e reutilização. |
| Armazenamento EC2 | EBS gp3 de 20 GB | Disponibiliza espaço para o sistema operacional, imagens Docker e dados locais. |
| Memória complementar | Swap de 2 GB | Auxilia em situações de pressão de memória durante a construção e execução do container, sem substituir a memória RAM. |
| Banco de dados privado | publicly_accessible = false | Impede a exposição pública direta do banco de dados. |
| Automação da inicialização | user_data.sh | Reduz a necessidade de configuração manual da instância EC2. |

## Componentes

### VPC

A VPC é definida pelo recurso aws_vpc.main, localizado no módulo networking.

- Região: us-east-1.
- Bloco CIDR padrão: 10.0.0.0/16.
- Resolução DNS: habilitada.
- DNS hostnames: habilitados.

Sua função é estabelecer uma rede virtual isolada para os recursos da aplicação e do banco de dados.

### Subnets

A infraestrutura possui quatro subnets distribuídas entre duas zonas de disponibilidade.

| Identificador | Tipo | CIDR | AZ | Finalidade |
|---|---|---|---|---|
| public_a | Pública | 10.0.1.0/24 | us-east-1a | Hospedagem da instância EC2. |
| public_b | Pública | 10.0.4.0/24 | us-east-1b | Disponibilidade de uma segunda subnet pública para expansão futura. |
| private_a | Privada | 10.0.2.0/24 | us-east-1a | Integração com o DB Subnet Group do RDS. |
| private_b | Privada | 10.0.3.0/24 | us-east-1b | Integração com o DB Subnet Group do RDS. |

As subnets públicas permitem a atribuição de endereços IP públicos. As subnets privadas são destinadas ao isolamento do banco de dados.

O RDS utiliza um grupo composto pelas duas subnets privadas, embora apenas uma instância de banco de dados seja provisionada.

### Internet Gateway e Route Table

O Internet Gateway permite a comunicação entre os recursos públicos da VPC e a Internet.

A tabela de roteamento pública possui uma rota padrão com destino 0.0.0.0/0 direcionada ao Internet Gateway.

Essa tabela está associada às duas subnets públicas. As subnets privadas não possuem rota direta para o Internet Gateway.

Essa configuração permite o acesso externo ao Moodle sem expor diretamente o banco de dados.

### Security Group — EC2

O Security Group da aplicação controla o tráfego de rede da instância EC2.

| Direção | Protocolo | Porta | Origem ou destino | Finalidade |
|---|---|---|---|---|
| Ingresso | TCP | 80 | 0.0.0.0/0 | Acesso HTTP ao Moodle. |
| Ingresso | TCP | 22 | CIDR definido em ssh_allowed_cidr | Acesso administrativo restrito. |
| Egresso | Todos | Todas | 0.0.0.0/0 | Comunicação externa e acesso aos serviços necessários. |

O endereço autorizado para SSH é informado por variável Terraform, sem exposição do endereço pessoal no repositório.

### Security Group — RDS

O Security Group do banco de dados permite conexões PostgreSQL originadas exclusivamente do Security Group da aplicação.

| Direção | Protocolo | Porta | Origem ou destino |
|---|---|---|---|
| Ingresso | TCP | 5432 | Security Group da EC2 |
| Egresso | Todos | Todas | 0.0.0.0/0 |

Dessa forma, o banco de dados não aceita conexões de entrada diretamente da Internet.

### Instância EC2

A instância EC2 é definida no módulo compute pelo recurso aws_instance.main.

- Tipo: t3.micro.
- Sistema operacional: Amazon Linux 2023.
- Arquitetura: x86_64.
- Subnet: public_a.
- Endereço IP público: habilitado.
- Armazenamento: 20 GB EBS gp3 criptografado.
- Perfil IAM: LabInstanceProfile.
- IMDSv2: obrigatório.
- Key pair: não configurado no Terraform atual.

A AMI é consultada dinamicamente por meio de um data source do Terraform.

O script user_data.sh executa automaticamente as seguintes operações durante a inicialização:

1. Configuração de 2 GB de memória swap.
2. Instalação do Docker Engine e do Git.
3. Instalação do Docker Compose v2.
4. Clonagem do repositório GitHub.
5. Obtenção do DNS público da instância por meio do IMDSv2.
6. Criação do arquivo .env com as configurações da aplicação.
7. Verificação da disponibilidade da porta do banco de dados.
8. Construção e inicialização do container Moodle.

O script entrypoint.sh realiza a instalação automática do Moodle e utiliza um marcador de instalação para evitar reinstalações indevidas durante reinicializações.

A instalação automática e a reinicialização foram testadas localmente. A autenticação inicial apresentou comportamento intermitente, ainda não completamente investigado.

O módulo disponibiliza os outputs public_ip e public_dns, utilizados para identificar o endereço de acesso à aplicação.

### RDS PostgreSQL

O banco de dados é definido no módulo database pelo recurso aws_db_instance.main.

- Identificador padrão: moodle-db.
- Engine: PostgreSQL.
- Versão: 15.
- Classe: db.t3.micro.
- Armazenamento: 20 GB SSD gp2.
- Criptografia do armazenamento: habilitada.
- Multi-AZ: desabilitado.
- Acesso público: desabilitado.
- Porta: 5432.
- DB Subnet Group: composto pelas duas subnets privadas.

O módulo database fornece os dados necessários para a conexão da aplicação, incluindo endereço, porta, nome do banco, usuário e senha.

Essas informações são consumidas pelo módulo compute, permitindo a configuração automatizada do Moodle.

A senha é definida como variável e output sensível.

A configuração acadêmica utiliza skip_final_snapshot = true, permitindo a remoção do ambiente sem criação de um snapshot final. Essa decisão reduz a possibilidade de custos residuais, mas implica perda dos dados caso a instância seja destruída sem backup.

## Segurança

A segurança da infraestrutura é baseada no isolamento de rede, no controle de acesso e na proteção das credenciais.

**Isolamento de rede:** o RDS permanece em subnets privadas, sem endereço público e sem rota direta para o Internet Gateway.

**Controle de acesso:** a porta PostgreSQL 5432 aceita conexões exclusivamente do Security Group da aplicação. O acesso SSH é restrito a um CIDR específico. As regras de saída permanecem abertas na configuração acadêmica.

**Gerenciamento de credenciais:** as senhas são fornecidas por variáveis sensíveis do Terraform, sem valores reais definidos diretamente no código-fonte. Os arquivos .env, terraform.tfvars e arquivos de estado são protegidos por regras do .gitignore.

**Proteção dos arquivos:** o script de inicialização utiliza umask 077 e define permissão 600 para o arquivo .env criado na EC2.

**Controle IAM:** a instância EC2 utiliza o LabInstanceProfile associado à LabRole existente no ambiente AWS Academy. Não são criados novos usuários ou papéis IAM.

**Criptografia:** os volumes EBS da EC2 e o armazenamento do RDS possuem criptografia habilitada.

**Proteção de metadados:** a instância exige IMDSv2 para acesso ao serviço de metadados.

**Limitações de segurança:** a marcação sensitive do Terraform oculta valores em determinadas saídas, mas não criptografa o arquivo de estado. As credenciais também são utilizadas no user_data da instância, exigindo controle de acesso a essas informações.

A aplicação utiliza HTTP, sem configuração de HTTPS. Portanto, o ambiente é destinado exclusivamente a fins acadêmicos e não deve receber dados pessoais ou credenciais de produção.

Em um ambiente de produção, recomenda-se utilizar HTTPS, AWS Secrets Manager, armazenamento remoto protegido do estado Terraform, políticas IAM específicas e versões atualizadas dos componentes da aplicação.

## Escalabilidade

A arquitetura atual foi projetada para atender a uma carga acadêmica reduzida, considerando os requisitos da avaliação e os recursos disponíveis no AWS Academy Learner Lab.

As principais limitações são:

- Uma única instância EC2 t3.micro.
- Capacidade limitada de memória e processamento.
- Uma única instância RDS db.t3.micro.
- Ausência de balanceamento de carga e escalabilidade automática.
- Banco de dados configurado em Single-AZ.

Para atender a uma demanda maior, a arquitetura poderá evoluir com:

- Application Load Balancer (ALB).
- Auto Scaling Group para as instâncias EC2.
- Amazon EFS para compartilhamento dos arquivos do Moodle.
- RDS Multi-AZ para maior disponibilidade.
- Monitoramento de recursos com Amazon CloudWatch.

Essas melhorias não foram implementadas devido ao escopo acadêmico e às limitações de custos do ambiente.

## Custo Estimado

Estimativa mensal para a infraestrutura provisionada pelo Terraform, calculada com base nos preços públicos da AWS para a região us-east-1 (Norte da Virgínia). Os valores utilizam 730 horas mensais, que correspondem a um mês de operação contínua.

| Componente | Especificação | Preço unitário | Quantidade | Custo mensal |
|---|---|---|---|---|
| EC2 — instância | t3.micro, Linux, On-Demand | $0,0104/hora | 730 horas | $7,59 |
| EC2 — armazenamento | EBS gp3, desempenho padrão | $0,08/GB-mês | 20 GB | $1,60 |
| EC2 — IPv4 público | 1 endereço público em uso | $0,005/hora | 730 horas | $3,65 |
| RDS — instância | db.t3.micro, PostgreSQL 15, Single-AZ, On-Demand | $0,018/hora | 730 horas | $13,14 |
| RDS — armazenamento | gp2 | $0,10/GB-mês | 20 GB | $2,00 |
| Transferência de dados | Saída para a internet | Gratuito até 100 GB/mês | 10 GB | $0,00 |
| **Total** | | | | **$27,98** |

**Observações:**

- A transferência de dados de saída para a internet é gratuita até 100 GB por mês, por conta AWS, conforme política da AWS em vigor desde 2021 e confirmada em 2024. Os 10 GB estimados estão dentro desse limite.
- O IPv4 público passou a ser cobrado em todas as instâncias a partir de 1º de fevereiro de 2024, incluindo instâncias EC2 com endereço público atribuído automaticamente, ao custo de $0,005 por hora.
- O armazenamento do RDS utiliza gp2, conforme configurado no Terraform (`storage_type = "gp2"`).
- Backups automáticos do RDS com retenção de até 7 dias são gratuitos até o limite de armazenamento provisionado (20 GB).
- A estimativa não inclui custos de snapshot manual, transferência de dados entre AZs nem serviços adicionais.
- Os preços são em dólares americanos, sem impostos, e podem variar. Consulte a [AWS Pricing Calculator](https://calculator.aws/) para uma estimativa personalizada e atualizada.