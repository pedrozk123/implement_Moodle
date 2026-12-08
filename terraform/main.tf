
module "networking" {
  source = "./modules/networking"

  project_name     = var.project_name
  vpc_cidr         = var.vpc_cidr
  ssh_allowed_cidr = var.ssh_allowed_cidr
}


module "database" {
  source = "./modules/database"

  project_name         = var.project_name
  private_subnet_ids   = module.networking.private_subnet_ids
  db_security_group_id = module.networking.db_security_group_id
  db_instance_class    = var.db_instance_class
  db_name              = var.db_name
  db_username          = var.db_username
  db_password          = var.db_password
}

module "compute" {
  source = "./modules/compute"

  project_name          = var.project_name
  ec2_instance_type     = var.ec2_instance_type
  public_subnet_id      = module.networking.public_subnet_ids[0]
  app_security_group_id = module.networking.app_security_group_id

  db_address  = module.database.db_address
  db_port     = module.database.db_port
  db_name     = module.database.db_name
  db_username = module.database.db_username
  db_password = module.database.db_password

  moodle_username  = var.moodle_username
  moodle_password  = var.moodle_password
  moodle_site_name = var.moodle_site_name
  repo_url         = var.repo_url
}

# TODO: Configurar backend remoto em ambiente de producao.
