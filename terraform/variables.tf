
variable "aws_region" {
  description = "Região AWS onde a infraestrutura será criada"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Nome do projeto"
  type        = string
  default     = "moodle"
}

variable "vpc_cidr" {
  description = "Bloco CIDR da VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "Zonas de disponibilidade utilizadas"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "ec2_instance_type" {
  description = "Tipo da instância EC2"
  type        = string
  default     = "t3.micro"
}

variable "db_instance_class" {
  description = "Classe da instância RDS"
  type        = string
  default     = "db.t3.micro"
}

variable "db_name" {
  description = "Nome do banco de dados"
  type        = string
  default     = "moodle"
}

variable "db_username" {
  description = "Usuário do banco de dados"
  type        = string
  default     = "moodle"
}

variable "db_password" {
  description = "Senha do banco de dados"
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[A-Za-z0-9!#%&*+=_-]{12,64}$", var.db_password))
    error_message = "A senha do banco deve ter entre 12 e 64 caracteres e utilizar apenas letras, numeros e os simbolos permitidos."
  }
}
variable "ssh_allowed_cidr" {
  description = "IP autorizado a acessar a EC2 por SSH"
  type        = string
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

  validation {
    condition = (
      can(regex("^[A-Za-z0-9!#%&*+=_-]{12,64}$", var.moodle_password)) &&
      can(regex("[A-Z]", var.moodle_password)) &&
      can(regex("[a-z]", var.moodle_password)) &&
      can(regex("[0-9]", var.moodle_password)) &&
      can(regex("[!#%&*+=_-]", var.moodle_password))
    )
    error_message = "A senha do Moodle deve ter entre 12 e 64 caracteres, incluindo maiuscula, minuscula, numero e simbolo permitido."
  }
}
variable "moodle_site_name" {
  description = "Nome exibido no site Moodle"
  type        = string
  default     = "Moodle Challenge"
}

variable "repo_url" {
  description = "URL do repositório GitHub"
  type        = string
}

# TODO: Configurar os valores obrigatorios via tfvars local.
