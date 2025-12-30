# Jenkins-Ansible Multi-Tier Deployment Demo

A complete, runnable Terraform project that creates a 4-VM AWS infrastructure demonstrating a Jenkins-Ansible deployment pipeline with full SSH automation.

## 🎯 Overview

This project creates:
- **Jenkins Server**: CI/CD orchestration with auto-configured pipeline
- **Ansible Master**: Playbook execution hub
- **Ansible Slave**: Intermediate deployment node
- **Application Server**: Hosts a Spring Boot CRUD application

### Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              AWS VPC (10.0.0.0/16)                          │
│                                                                             │
│  ┌──────────────────────────────────────────────────────────────────────┐   │
│  │                     Public Subnet (10.0.1.0/24)                      │   │
│  │                                                                      │   │
│  │  ┌──────────────┐    SSH Key 1    ┌──────────────┐                  │   │
│  │  │   Jenkins    │ ─────────────► │Ansible Master│                  │   │
│  │  │   Server     │                 │              │                  │   │
│  │  │  :8080 (Web) │                 │  Playbooks   │                  │   │
│  │  └──────────────┘                 └──────────────┘                  │   │
│  │         │                                │                          │   │
│  │         │ Local SSH                      │ SSH Key 2                │   │
│  │         │                                ▼                          │   │
│  │         │                         ┌──────────────┐                  │   │
│  │         │                         │Ansible Slave │                  │   │
│  │         │                         │              │                  │   │
│  │         │                         │  Deployment  │                  │   │
│  │         │                         │    Agent     │                  │   │
│  │         │                         └──────────────┘                  │   │
│  │         │                                │                          │   │
│  │         │                                │ SSH Key 3                │   │
│  │         │                                ▼                          │   │
│  │         │                         ┌──────────────┐                  │   │
│  │         │                         │ Application  │                  │   │
│  │         └───── Smoke Test ──────► │   Server     │                  │   │
│  │                                   │  :8080 (App) │                  │   │
│  │                                   │ Spring Boot  │                  │   │
│  │                                   └──────────────┘                  │   │
│  └──────────────────────────────────────────────────────────────────────┘   │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘

Deployment Flow:
================
1. Jenkins builds JAR (Maven)
2. Jenkins SCPs JAR to Ansible Master
3. Jenkins SSHs to Master, runs ansible-playbook
4. Ansible connects to Slave
5. Slave SCPs JAR to App Server
6. Slave restarts App service via SSH
7. Jenkins runs smoke test
```

## ✅ Features

- **Zero Manual Steps**: Everything automated including Jenkins setup
- **Automatic SSH Chain**: Pre-configured hop-by-hop SSH keys
- **Security Groups**: Proper network isolation between tiers
- **Sanity Report**: Automatic validation at end of `terraform apply`
- **Spring Boot App**: Simple CRUD REST API with H2 database

## 📋 Prerequisites

1. **AWS Account** with appropriate permissions
2. **AWS CLI** configured with credentials
3. **Terraform** >= 1.5.0
4. **Bash** shell (Git Bash on Windows, or WSL)
5. **jq** (for JSON parsing in sanity script)
6. **curl** (for HTTP testing)

### Install Prerequisites (Windows)

```powershell
# Install Chocolatey if not already installed
Set-ExecutionPolicy Bypass -Scope Process -Force
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
iex ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))

# Install required tools
choco install terraform awscli git jq curl -y

# Configure AWS CLI
aws configure
```

### Install Prerequisites (Linux/Mac)

```bash
# Install Terraform
curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo apt-key add -
sudo apt-add-repository "deb [arch=amd64] https://apt.releases.hashicorp.com $(lsb_release -cs) main"
sudo apt-get update && sudo apt-get install terraform

# Install AWS CLI
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip awscliv2.zip && sudo ./aws/install

# Install jq
sudo apt-get install jq

# Configure AWS
aws configure
```

## 🚀 Quick Start

### 1. Clone and Navigate

```bash
cd ansible-jenkins
```

### 2. Configure Variables (Optional)

Edit `terraform/variables.tf` or create `terraform/terraform.tfvars`:

```hcl
# terraform/terraform.tfvars
aws_region     = "us-east-1"
instance_type  = "t3.medium"
my_cidr        = "YOUR_IP/32"  # Your public IP for SSH access (use 0.0.0.0/0 for demo)
```

### 3. Initialize and Apply

```bash
cd terraform

# Initialize Terraform
terraform init

# Review the plan
terraform plan

# Apply (this will take ~10-15 minutes)
terraform apply
```

### 4. Review Sanity Report

After `terraform apply` completes, check the sanity report:

```bash
cat sanity-report.txt
```

Expected output:
```
================================================================================
                        SANITY REPORT
================================================================================
Generated: 2025-12-30 10:30:45 UTC
================================================================================

INFRASTRUCTURE DETAILS:
-----------------------
Jenkins Server:
  Public IP:  54.xxx.xxx.xxx
  Private IP: 10.0.1.xxx
  ...

================================================================================
                        TEST RESULTS
================================================================================

[PASS] Jenkins HTTP Reachable
[PASS] SSH Local->Jenkins
[PASS] SSH Jenkins->Master
[PASS] SSH Master->Slave
[PASS] SSH Slave->App
[PASS] Jenkins Job Triggered
[PASS] Jenkins Job Completed
[PASS] App Endpoint Reachable
```

### 5. Access Jenkins

```bash
# Get Jenkins URL and password
terraform output jenkins_url
terraform output jenkins_admin_password

# Open in browser (no unlock wizard!)
# Login: admin / <password from output>
```

### 6. Verify Application

```bash
# Get App URL
terraform output app_url

# Test CRUD endpoints
curl http://<APP_IP>:8080/items
curl http://<APP_IP>:8080/items/health

# Create an item
curl -X POST http://<APP_IP>:8080/items \
  -H "Content-Type: application/json" \
  -d '{"name": "Test Item", "quantity": 100}'
```

## 📂 Project Structure

```
.
├── terraform/
│   ├── main.tf              # Main infrastructure (VPC, EC2, Security Groups)
│   ├── variables.tf         # Input variables
│   ├── outputs.tf           # Output values
│   ├── versions.tf          # Provider versions
│   ├── cloudinit/
│   │   ├── jenkins.yaml     # Jenkins server cloud-init
│   │   ├── ansible-master.yaml
│   │   ├── ansible-slave.yaml
│   │   └── app.yaml
│   ├── scripts/
│   │   ├── sanity.sh        # End-of-apply sanity check
│   │   └── trigger_jenkins_job.sh
│   └── .keys/               # Generated SSH keys (gitignored)
├── ansible/
│   ├── deploy.yml           # Deployment playbook
│   ├── ansible.cfg
│   └── inventory/
├── app/
│   ├── pom.xml
│   └── src/main/java/com/demo/crud/
│       ├── CrudApplication.java
│       ├── Item.java
│       ├── ItemRepository.java
│       ├── ItemController.java
│       └── DataInitializer.java
├── Jenkinsfile
└── README.md
```

## 🔐 SSH Chain Details

The project automatically configures hop-by-hop SSH access:

```
┌─────────────┐     Key 1      ┌─────────────┐     Key 2      ┌─────────────┐     Key 3      ┌─────────────┐
│   Local     │ ────────────► │   Jenkins   │ ────────────► │   Master    │ ────────────► │    Slave    │
│   Machine   │               │             │               │             │               │             │
└─────────────┘               └─────────────┘               └─────────────┘               └─────────────┘
                                    │                             │                             │
                                    │                             │                             │ Key 3
                                    │                             │                             ▼
                                    │                             │                       ┌─────────────┐
                                    │                             │                       │     App     │
                                    └─────────────────────────────┴───────────────────────┤   Server    │
                                                                                          └─────────────┘
```

### SSH Host Aliases

Each machine has pre-configured SSH host aliases:

| From | Host Alias | Target |
|------|------------|--------|
| Jenkins | `ansible-master` | Ansible Master (private IP) |
| Ansible Master | `ansible-slave` | Ansible Slave (private IP) |
| Ansible Slave | `app-server` | Application Server (private IP) |

### Test SSH Chain Manually

```bash
# SSH to Jenkins
ssh -i terraform/.keys/local_to_jenkins.pem ubuntu@<JENKINS_PUBLIC_IP>

# From Jenkins, hop to Master
ssh ansible-master

# From Master, hop to Slave
ssh ansible-slave

# From Slave, hop to App
ssh app-server

# Full chain in one command (from local)
ssh -i terraform/.keys/local_to_jenkins.pem ubuntu@<JENKINS_IP> \
  "ssh ansible-master 'ssh ansible-slave \"ssh app-server hostname\"'"
```

## 🔧 Jenkins Pipeline

The auto-created pipeline `java-crud-deploy` performs:

1. **Build**: `mvn clean package -DskipTests`
2. **Copy to Master**: SCP artifact via `ansible-master` host alias
3. **Deploy via Ansible**: SSH to Master, run `ansible-playbook deploy.yml`
4. **Smoke Test**: Verify application endpoint

### Trigger Pipeline Manually

```bash
# From Jenkins UI
# Navigate to job "java-crud-deploy" and click "Build Now"

# Or via API
./terraform/scripts/trigger_jenkins_job.sh <JENKINS_IP> 8080 admin <PASSWORD>
```

## 🛡️ Security Groups

| Security Group | Inbound Rules |
|----------------|---------------|
| Jenkins SG | 22 from my_cidr, 8080 from 0.0.0.0/0 |
| Ansible Master SG | 22 from Jenkins SG only |
| Ansible Slave SG | 22 from Ansible Master SG only |
| App SG | 22 from Ansible Slave SG only, 8080 from 0.0.0.0/0 |

## 📊 REST API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | /items | Get all items |
| GET | /items/{id} | Get item by ID |
| POST | /items | Create item |
| PUT | /items/{id} | Update item |
| DELETE | /items/{id} | Delete item |
| GET | /items/health | Health check |
| GET | /items/search?name=x | Search items |

### Example API Calls

```bash
APP_URL="http://<APP_IP>:8080"

# List all items
curl $APP_URL/items

# Create item
curl -X POST $APP_URL/items \
  -H "Content-Type: application/json" \
  -d '{"name": "Widget", "quantity": 50}'

# Get item by ID
curl $APP_URL/items/1

# Update item
curl -X PUT $APP_URL/items/1 \
  -H "Content-Type: application/json" \
  -d '{"name": "Updated Widget", "quantity": 75}'

# Delete item
curl -X DELETE $APP_URL/items/1

# Health check
curl $APP_URL/items/health
```

## 🔍 Troubleshooting

### View Cloud-Init Logs

```bash
# SSH to any instance
ssh -i terraform/.keys/local_to_jenkins.pem ubuntu@<IP>

# View cloud-init output
sudo cat /var/log/cloud-init-output.log

# View cloud-init status
cloud-init status
```

### Check Jenkins Logs

```bash
ssh -i terraform/.keys/local_to_jenkins.pem ubuntu@<JENKINS_IP>
sudo journalctl -u jenkins -f
```

### Check Application Logs

```bash
# Via SSH chain
ssh -i terraform/.keys/local_to_jenkins.pem ubuntu@<JENKINS_IP> \
  "ssh ansible-master 'ssh ansible-slave \"ssh app-server sudo journalctl -u crud-app -f\"'"
```

### Common Issues

1. **Jenkins not accessible**: Wait 5-10 minutes for cloud-init to complete
2. **SSH connection refused**: Security group or cloud-init still running
3. **Pipeline fails**: Check Maven build logs in Jenkins console
4. **App not responding**: Check systemd service status on App Server

### Verify Services

```bash
# Jenkins
curl http://<JENKINS_IP>:8080/login

# Application
curl http://<APP_IP>:8080/items/health

# SSH chain
ssh -i terraform/.keys/local_to_jenkins.pem ubuntu@<JENKINS_IP> \
  "ssh ansible-master 'ssh ansible-slave \"ssh app-server echo SUCCESS\"'"
```

## 🧹 Cleanup

```bash
cd terraform
terraform destroy
```

**Note**: This will destroy all resources including the generated SSH keys.

## 📝 Variables Reference

| Variable | Default | Description |
|----------|---------|-------------|
| `aws_region` | us-east-1 | AWS region |
| `instance_type` | t3.medium | EC2 instance type |
| `my_cidr` | 0.0.0.0/0 | CIDR for SSH access to Jenkins |
| `vpc_cidr` | 10.0.0.0/16 | VPC CIDR block |
| `public_subnet_cidr` | 10.0.1.0/24 | Public subnet CIDR |
| `project_name` | jenkins-ansible-demo | Resource naming prefix |
| `app_port` | 8080 | Application port |
| `jenkins_port` | 8080 | Jenkins port |
| `jenkins_admin_user` | admin | Jenkins admin username |
| `enable_sanity_check` | true | Run sanity check after apply |
| `sanity_timeout_minutes` | 20 | Sanity check timeout |

## 📤 Outputs Reference

| Output | Description |
|--------|-------------|
| `jenkins_url` | Jenkins web UI URL |
| `app_url` | Application URL |
| `jenkins_admin_password` | Jenkins admin password (sensitive) |
| `ssh_to_jenkins` | SSH command for Jenkins |
| `*_public_ip` | Public IPs of all instances |
| `*_private_ip` | Private IPs of all instances |
| `sanity_report_path` | Path to sanity report |

## 📜 License

MIT License - Feel free to use and modify for your needs.

## 🤝 Contributing

Contributions welcome! Please open an issue or PR.
