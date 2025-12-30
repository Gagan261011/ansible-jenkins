# =============================================================================
# Main Terraform Configuration
# =============================================================================

# -----------------------------------------------------------------------------
# Data Sources
# -----------------------------------------------------------------------------

# Get latest Ubuntu 22.04 AMI
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# -----------------------------------------------------------------------------
# Random Resources
# -----------------------------------------------------------------------------

# Generate Jenkins admin password
resource "random_password" "jenkins_admin" {
  length  = 16
  special = false
}

# -----------------------------------------------------------------------------
# SSH Keys (Critical for automated SSH chain)
# -----------------------------------------------------------------------------

# Key for local machine -> Jenkins SSH access
resource "tls_private_key" "local_to_jenkins" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# Key for Jenkins -> Ansible Master
resource "tls_private_key" "jenkins_to_master" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# Key for Ansible Master -> Ansible Slave
resource "tls_private_key" "master_to_slave" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# Key for Ansible Slave -> Application Server
resource "tls_private_key" "slave_to_app" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# AWS Key Pair for local -> Jenkins access
resource "aws_key_pair" "local_to_jenkins" {
  key_name   = "${var.project_name}-local-jenkins"
  public_key = tls_private_key.local_to_jenkins.public_key_openssh

  tags = {
    Name = "${var.project_name}-local-jenkins-key"
  }
}

# Save local-to-jenkins private key locally for sanity script
resource "local_file" "local_to_jenkins_key" {
  content         = tls_private_key.local_to_jenkins.private_key_pem
  filename        = "${path.module}/.keys/local_to_jenkins.pem"
  file_permission = "0600"
}

# -----------------------------------------------------------------------------
# VPC and Networking
# -----------------------------------------------------------------------------

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "${var.project_name}-vpc"
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-igw"
  }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet_cidr
  map_public_ip_on_launch = true
  availability_zone       = "${var.aws_region}a"

  tags = {
    Name = "${var.project_name}-public-subnet"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "${var.project_name}-public-rt"
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# -----------------------------------------------------------------------------
# Security Groups
# -----------------------------------------------------------------------------

# Jenkins Security Group
resource "aws_security_group" "jenkins" {
  name        = "${var.project_name}-jenkins-sg"
  description = "Security group for Jenkins server"
  vpc_id      = aws_vpc.main.id

  # SSH from my_cidr (for local access and sanity checks)
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_cidr]
    description = "SSH from allowed CIDR"
  }

  # Jenkins web UI
  ingress {
    from_port   = var.jenkins_port
    to_port     = var.jenkins_port
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Jenkins web UI"
  }

  # Allow all outbound
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-jenkins-sg"
  }
}

# Ansible Master Security Group
resource "aws_security_group" "ansible_master" {
  name        = "${var.project_name}-ansible-master-sg"
  description = "Security group for Ansible Master"
  vpc_id      = aws_vpc.main.id

  # SSH only from Jenkins SG
  ingress {
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.jenkins.id]
    description     = "SSH from Jenkins only"
  }

  # Allow all outbound
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-ansible-master-sg"
  }
}

# Ansible Slave Security Group
resource "aws_security_group" "ansible_slave" {
  name        = "${var.project_name}-ansible-slave-sg"
  description = "Security group for Ansible Slave"
  vpc_id      = aws_vpc.main.id

  # SSH only from Ansible Master SG
  ingress {
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.ansible_master.id]
    description     = "SSH from Ansible Master only"
  }

  # Allow all outbound
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-ansible-slave-sg"
  }
}

# Application Server Security Group
resource "aws_security_group" "app" {
  name        = "${var.project_name}-app-sg"
  description = "Security group for Application Server"
  vpc_id      = aws_vpc.main.id

  # SSH only from Ansible Slave SG
  ingress {
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.ansible_slave.id]
    description     = "SSH from Ansible Slave only"
  }

  # Application port
  ingress {
    from_port   = var.app_port
    to_port     = var.app_port
    protocol    = "tcp"
    cidr_blocks = [var.app_allowed_cidr]
    description = "Application HTTP"
  }

  # Allow all outbound
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-app-sg"
  }
}

# -----------------------------------------------------------------------------
# EC2 Instances
# -----------------------------------------------------------------------------

# Application Server (created first to get its private IP)
resource "aws_instance" "app" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.app.id]
  key_name               = aws_key_pair.local_to_jenkins.key_name

  user_data = templatefile("${path.module}/cloudinit/app.yaml", {
    slave_to_app_public_key = tls_private_key.slave_to_app.public_key_openssh
  })

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  tags = {
    Name = "${var.project_name}-app-server"
  }
}

# Ansible Slave
resource "aws_instance" "ansible_slave" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.ansible_slave.id]
  key_name               = aws_key_pair.local_to_jenkins.key_name

  user_data = templatefile("${path.module}/cloudinit/ansible-slave.yaml", {
    master_to_slave_public_key = tls_private_key.master_to_slave.public_key_openssh
    slave_to_app_private_key   = tls_private_key.slave_to_app.private_key_pem
    app_private_ip             = aws_instance.app.private_ip
  })

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  tags = {
    Name = "${var.project_name}-ansible-slave"
  }

  depends_on = [aws_instance.app]
}

# Ansible Master
resource "aws_instance" "ansible_master" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.ansible_master.id]
  key_name               = aws_key_pair.local_to_jenkins.key_name

  user_data = templatefile("${path.module}/cloudinit/ansible-master.yaml", {
    jenkins_to_master_public_key = tls_private_key.jenkins_to_master.public_key_openssh
    master_to_slave_private_key  = tls_private_key.master_to_slave.private_key_pem
    slave_private_ip             = aws_instance.ansible_slave.private_ip
    app_private_ip               = aws_instance.app.private_ip
  })

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  tags = {
    Name = "${var.project_name}-ansible-master"
  }

  depends_on = [aws_instance.ansible_slave]
}

# Jenkins Server
resource "aws_instance" "jenkins" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.jenkins.id]
  key_name               = aws_key_pair.local_to_jenkins.key_name

  user_data = base64encode(templatefile("${path.module}/cloudinit/jenkins.yaml", {
    local_to_jenkins_public_key    = tls_private_key.local_to_jenkins.public_key_openssh
    jenkins_to_master_private_key  = tls_private_key.jenkins_to_master.private_key_pem
    master_private_ip              = aws_instance.ansible_master.private_ip
    slave_private_ip               = aws_instance.ansible_slave.private_ip
    app_private_ip                 = aws_instance.app.private_ip
    app_public_ip                  = aws_instance.app.public_ip
    jenkins_admin_user             = var.jenkins_admin_user
    jenkins_admin_password         = random_password.jenkins_admin.result
    jenkins_port                   = var.jenkins_port
    app_port                       = var.app_port
  }))

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
  }

  tags = {
    Name = "${var.project_name}-jenkins"
  }

  depends_on = [aws_instance.ansible_master]
}

# -----------------------------------------------------------------------------
# Wait for instances to be ready
# -----------------------------------------------------------------------------

resource "time_sleep" "wait_for_instances" {
  depends_on = [
    aws_instance.jenkins,
    aws_instance.ansible_master,
    aws_instance.ansible_slave,
    aws_instance.app
  ]

  create_duration = "180s" # Wait 3 minutes for cloud-init
}

# -----------------------------------------------------------------------------
# Sanity Check (Runs at end of terraform apply)
# -----------------------------------------------------------------------------

resource "null_resource" "sanity_check" {
  count = var.enable_sanity_check ? 1 : 0

  depends_on = [
    time_sleep.wait_for_instances,
    local_file.local_to_jenkins_key
  ]

  triggers = {
    always_run = timestamp()
  }

  provisioner "local-exec" {
    command     = "bash ${path.module}/scripts/sanity.sh"
    interpreter = ["bash", "-c"]

    environment = {
      JENKINS_PUBLIC_IP     = aws_instance.jenkins.public_ip
      JENKINS_PRIVATE_IP    = aws_instance.jenkins.private_ip
      MASTER_PUBLIC_IP      = aws_instance.ansible_master.public_ip
      MASTER_PRIVATE_IP     = aws_instance.ansible_master.private_ip
      SLAVE_PUBLIC_IP       = aws_instance.ansible_slave.public_ip
      SLAVE_PRIVATE_IP      = aws_instance.ansible_slave.private_ip
      APP_PUBLIC_IP         = aws_instance.app.public_ip
      APP_PRIVATE_IP        = aws_instance.app.private_ip
      JENKINS_PORT          = var.jenkins_port
      APP_PORT              = var.app_port
      JENKINS_ADMIN_USER    = var.jenkins_admin_user
      JENKINS_ADMIN_PASSWORD = random_password.jenkins_admin.result
      SSH_KEY_PATH          = "${path.module}/.keys/local_to_jenkins.pem"
      REPORT_PATH           = "${path.module}/sanity-report.txt"
      TIMEOUT_MINUTES       = var.sanity_timeout_minutes
    }
  }
}
