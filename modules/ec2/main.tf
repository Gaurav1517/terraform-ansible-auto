data "aws_ami" "ubuntu_jammy" {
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

resource "aws_instance" "controller" {
  ami                         = data.aws_ami.ubuntu_jammy.id
  instance_type               = var.controller_instance_type
  subnet_id                   = var.public_subnet_ids[0]
  vpc_security_group_ids      = [var.controller_sg_id]
  associate_public_ip_address = true
  key_name                    = var.key_name

  root_block_device {
    volume_size = var.root_volume_size_gb
    volume_type = "gp3"
  }

  tags = {
    Name = "${var.project_name}-controller"
  }
}

resource "aws_instance" "app" {
  ami                         = data.aws_ami.ubuntu_jammy.id
  instance_type               = var.app_instance_type
  subnet_id                   = var.public_subnet_ids[length(var.public_subnet_ids) > 1 ? 1 : 0]
  vpc_security_group_ids      = [var.app_sg_id]
  associate_public_ip_address = true
  key_name                    = var.key_name

  root_block_device {
    volume_size = var.root_volume_size_gb
    volume_type = "gp3"
  }

  tags = {
    Name = "${var.project_name}-app"
  }
}
