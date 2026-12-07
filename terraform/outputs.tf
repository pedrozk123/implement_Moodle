output "public_ip" {
  description = "IP publico da instancia EC2"
  value       = module.compute.public_ip
}

output "public_dns" {
  description = "DNS publico da instancia EC2"
  value       = module.compute.public_dns
}

output "moodle_url" {
  description = "URL de acesso ao Moodle"
  value       = "http://${module.compute.public_dns}"
}

output "db_address" {
  description = "Endereco privado do banco de dados RDS"
  value       = module.database.db_address
}

output "db_port" {
  description = "Porta do banco de dados PostgreSQL"
  value       = module.database.db_port
}

output "db_name" {
  description = "Nome do banco de dados"
  value       = module.database.db_name
}

# TODO: Integrar os outputs ao monitoramento da infraestrutura.
