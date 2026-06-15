
# Security Group for Jenkins Infrastructure
resource "aws_security_group" "jenkins_sg" {
  name        = "jenkins-security-group"
  description = "Allow Web, SSH, and Master/Agent communication"
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "allow_ssh" {
  security_group_id = aws_security_group.jenkins_sg.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 22
  ip_protocol       = "tcp"
  to_port           = 22
}

# Jenkins Web UI (Master Only)
resource "aws_vpc_security_group_ingress_rule" "allow_ui" {
  security_group_id = aws_security_group.jenkins_sg.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 8080
  ip_protocol       = "tcp"
  to_port           = 8080
}

resource "aws_vpc_security_group_ingress_rule" "allow_all" {
  security_group_id = aws_security_group.jenkins_sg.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 5000
  ip_protocol       = "tcp"
  to_port           = 5000
}

#  allow outbound internet traffic
resource "aws_vpc_security_group_egress_rule" "allow_outbound" {
  security_group_id = aws_security_group.jenkins_sg.id
  from_port         = 0
  to_port           = 0
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}


resource "tls_private_key" "vm_key" {
  algorithm = "ED25519"
}

resource "aws_key_pair" "deployer_key" {
  key_name   = "jenkins-ssh-key"
  public_key = tls_private_key.vm_key.public_key_openssh
}

resource "local_file" "private_key_pem" {
  content         = tls_private_key.vm_key.private_key_openssh
  filename        = "${path.module}/../../jenkins-ssh-key.pem"
  file_permission = "0600"
}


# 1. Jenkins Master VM
resource "aws_instance" "jenkins_master" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.public_subnet_id
  vpc_security_group_ids = [aws_security_group.jenkins_sg.id]
  key_name               = aws_key_pair.deployer_key.key_name
  iam_instance_profile   = "LabInstanceProfile"
  
  root_block_device {
    volume_size = 20
  }

  # Everything handled inside user_data sequentially to prevent script locks
  user_data = <<-EOF
              #!/bin/bash
              set -e

              # 1. Install Java 21 & dependencies
              sudo apt-get update -y
              sudo apt-get install -y fontconfig openjdk-21-jre

              # 2. Add modern Jenkins Key and Repository
              sudo wget -O /etc/apt/keyrings/jenkins-keyring.asc \
                https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key
              
              echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] \
                https://pkg.jenkins.io/debian-stable binary/" | sudo tee \
                /etc/apt/sources.list.d/jenkins.list > /dev/null

              # 3. Install Jenkins
              sudo apt-get update -y
              sudo apt-get install jenkins -y

              # 4. Start Jenkins
              sudo systemctl daemon-reload
              sudo systemctl enable jenkins
              sudo systemctl start jenkins
              EOF

  tags = { Name = "jenkins-master" }

  # NOTE: The connection, file, and remote-exec blocks have been 
  # completely removed to ensure a clean deployment.
}

# 2. Jenkins Slave / Agent VM
resource "aws_instance" "jenkins_slave" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.public_subnet_id
  vpc_security_group_ids = [aws_security_group.jenkins_sg.id]
  iam_instance_profile   = "LabInstanceProfile"
  key_name               = aws_key_pair.deployer_key.key_name
  
  root_block_device {
    volume_size = 20
  }

  user_data = <<-EOF
              #!/bin/bash
              set -e
              sudo apt-get update -y
              sudo apt-get install fontconfig openjdk-21-jre git build-essential -y
              sudo mkdir -p /var/jenkins
              sudo chown -R ubuntu:ubuntu /var/jenkins
              EOF

  tags = { Name = "jenkins-slave-agent" }
}

# 3. App Server
resource "aws_instance" "app_server" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.public_subnet_id
  vpc_security_group_ids = [aws_security_group.jenkins_sg.id]
  iam_instance_profile   = "LabInstanceProfile"
  key_name               = aws_key_pair.deployer_key.key_name
  
  root_block_device {
    volume_size = 20
  }

  user_data = <<-EOF
              #!/bin/bash
              set -e
              sudo apt-get update -y
              sudo apt-get install fontconfig openjdk-21-jre git build-essential -y
              sudo mkdir -p /var/jenkins
              sudo chown -R ubuntu:ubuntu /var/jenkins
              EOF

  tags = { Name = "app-server" }
}