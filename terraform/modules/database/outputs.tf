
output "db_endpoint" {
  description = "Endpoint de conexão do RDS"
  value       = aws_db_instance.main.endpoint
}

output "db_address" {
  description = "Endereço do banco de dados"
  value       = aws_db_instance.main.address
}

output "db_port" {
  description = "Porta do banco de dados"
  value       = aws_db_instance.main.port
}

output "db_name" {
  description = "Nome do banco de dados"
  value       = aws_db_instance.main.db_name
}

output "db_username" {
  description = "Usuario do banco de dados"
  value       = aws_db_instance.main.username
}

output "db_password" {
  description = "Senha do banco de dados"
  value       = var.db_password
  sensitive   = true
}

# TODO: Avaliar integracao com um gerenciador de segredos.
