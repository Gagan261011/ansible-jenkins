# =============================================================================
# Terraform Outputs
# =============================================================================

# -----------------------------------------------------------------------------
# URLs
# -----------------------------------------------------------------------------

output "jenkins_url" {
  description = "URL to access Jenkins web UI"
  value       = "http://${aws_instance.jenkins.public_ip}:${var.jenkins_port}"
}

output "app_url" {
  description = "URL to access the Java CRUD application"
  value       = "http://${aws_instance.app.public_ip}:${var.app_port}"
}

output "app_items_endpoint" {
  description = "REST endpoint for items CRUD"
  value       = "http://${aws_instance.app.public_ip}:${var.app_port}/items"
}

# -----------------------------------------------------------------------------
# Jenkins Credentials
# -----------------------------------------------------------------------------

output "jenkins_admin_user" {
  description = "Jenkins admin username"
  value       = var.jenkins_admin_user
}

output "jenkins_admin_password" {
  description = "Jenkins admin password"
  value       = random_password.jenkins_admin.result
  sensitive   = true
}

# -----------------------------------------------------------------------------
# Public IPs
# -----------------------------------------------------------------------------

output "jenkins_public_ip" {
  description = "Jenkins server public IP"
  value       = aws_instance.jenkins.public_ip
}

output "ansible_master_public_ip" {
  description = "Ansible Master public IP"
  value       = aws_instance.ansible_master.public_ip
}

output "ansible_slave_public_ip" {
  description = "Ansible Slave public IP"
  value       = aws_instance.ansible_slave.public_ip
}

output "app_public_ip" {
  description = "Application server public IP"
  value       = aws_instance.app.public_ip
}

# -----------------------------------------------------------------------------
# Private IPs
# -----------------------------------------------------------------------------

output "jenkins_private_ip" {
  description = "Jenkins server private IP"
  value       = aws_instance.jenkins.private_ip
}

output "ansible_master_private_ip" {
  description = "Ansible Master private IP"
  value       = aws_instance.ansible_master.private_ip
}

output "ansible_slave_private_ip" {
  description = "Ansible Slave private IP"
  value       = aws_instance.ansible_slave.private_ip
}

output "app_private_ip" {
  description = "Application server private IP"
  value       = aws_instance.app.private_ip
}

# -----------------------------------------------------------------------------
# SSH Access Information
# -----------------------------------------------------------------------------

output "ssh_to_jenkins" {
  description = "Command to SSH to Jenkins server"
  value       = "ssh -i terraform/.keys/local_to_jenkins.pem ubuntu@${aws_instance.jenkins.public_ip}"
}

output "ssh_key_path" {
  description = "Path to SSH private key for Jenkins access"
  value       = "${path.module}/.keys/local_to_jenkins.pem"
}

# -----------------------------------------------------------------------------
# Sanity Report
# -----------------------------------------------------------------------------

output "sanity_report_path" {
  description = "Path to the sanity report file"
  value       = var.enable_sanity_check ? "${path.module}/sanity-report.txt" : "Sanity check disabled"
}

# -----------------------------------------------------------------------------
# Summary
# -----------------------------------------------------------------------------

output "deployment_summary" {
  description = "Summary of the deployment"
  value       = <<-EOT

    ╔══════════════════════════════════════════════════════════════════════╗
    ║                    DEPLOYMENT SUMMARY                                ║
    ╠══════════════════════════════════════════════════════════════════════╣
    ║                                                                      ║
    ║  Jenkins URL:     http://${aws_instance.jenkins.public_ip}:${var.jenkins_port}
    ║  Jenkins User:    ${var.jenkins_admin_user}
    ║  Jenkins Pass:    Run 'terraform output jenkins_admin_password'
    ║                                                                      ║
    ║  App URL:         http://${aws_instance.app.public_ip}:${var.app_port}/items
    ║                                                                      ║
    ║  SSH Chain:                                                          ║
    ║    Local -> Jenkins: ssh -i terraform/.keys/local_to_jenkins.pem ubuntu@${aws_instance.jenkins.public_ip}
    ║    Jenkins -> Master: ssh ansible-master
    ║    Master -> Slave:   ssh ansible-slave
    ║    Slave -> App:      ssh app-server
    ║                                                                      ║
    ║  Sanity Report:   terraform/sanity-report.txt                        ║
    ║                                                                      ║
    ╚══════════════════════════════════════════════════════════════════════╝
    
  EOT
}
