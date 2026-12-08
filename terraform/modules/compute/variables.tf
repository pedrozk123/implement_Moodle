
variable "project_name" {
  description = "Nome do projeto"
  type        = string
}

variable "ec2_instance_type" {
  description = "Tipo da instância EC2"
  type        = string
}

variable "public_subnet_id" {
  description = "ID da subnet pública da EC2"
  type        = string
}

variable "app_security_group_id" {
  description = "ID do Security Group da aplicação"
  type        = string
}

variable "db_address" {
  description = "Endereço do banco de dados RDS"
  type        = string
}

variable "db_port" {
  description = "Porta do banco de dados"
  type        = number
}

variable "db_name" {
  description = "Nome do banco de dados"
  type        = string
}

variable "db_username" {
  description = "Usuário do banco de dados"
  type        = string
}

variable "db_password" {
  description = "Senha do banco de dados"
  type        = string
  sensitive   = true
}

variable "moodle_username" {
  description = "Usuário administrador do Moodle"
  type        = string
  default     = "admin"
}

variable "moodle_password" {
  description = "Senha do administrador do Moodle"
  type        = string
  sensitive   = true
}

variable "moodle_site_name" {
  description = "Nome exibido no site Moodle"
  type        = string
  default     = "Moodle Challenge"
}

variable "repo_url" {
  description = "URL do repositório para clone no user_data.sh"
  type        = string
}

# TODO: Avaliar dimensionamento para producao.
