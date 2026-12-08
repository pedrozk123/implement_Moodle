
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-kernel-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}


data "aws_iam_instance_profile" "lab_role" {
  name = "LabInstanceProfile"
}


resource "aws_instance" "main" {
  ami                         = data.aws_ami.amazon_linux.id
  instance_type               = var.ec2_instance_type
  subnet_id                   = var.public_subnet_id
  vpc_security_group_ids      = [var.app_security_group_id]
  associate_public_ip_address = true
  iam_instance_profile        = data.aws_iam_instance_profile.lab_role.name

  user_data = templatefile("${path.module}/user_data.sh", {
    repo_url             = var.repo_url
    db_address           = var.db_address
    db_port              = var.db_port
    db_name              = var.db_name
    db_username          = var.db_username
    db_password_env      = "'${replace(var.db_password, "'", "\\'")}'"
    moodle_username      = var.moodle_username
    moodle_password_env  = "'${replace(var.moodle_password, "'", "\\'")}'"
    moodle_site_name_env = "'${replace(var.moodle_site_name, "'", "\\'")}'"
  })

  user_data_replace_on_change = false

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    volume_size           = 20
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  tags = {
    Name = "${var.project_name}-ec2"
  }
}

# TODO: Avaliar monitoramento da instancia EC2.
