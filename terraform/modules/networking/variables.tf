
variable "vpc_cidr" {
  description = "Bloco CIDR da VPC"
  type        = string
}

variable "project_name" {
  description = "Nome do projeto"
  type        = string
}


variable "ssh_allowed_cidr" {
  description = "IP autorizado a acessar a EC2 por SSH"
  type        = string
}

# TODO: Revisar os CIDRs antes de um novo deploy.
