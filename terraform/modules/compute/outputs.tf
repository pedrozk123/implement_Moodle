output "public_ip" {
  description = "IP público da instância EC2"
  value       = aws_instance.main.public_ip
}

output "public_dns" {
  description = "DNS público da instância EC2"
  value       = aws_instance.main.public_dns
}

# TODO: Integrar os enderecos ao monitoramento.
