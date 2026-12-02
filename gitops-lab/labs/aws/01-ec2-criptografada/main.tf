# Módulo 16 — EC2 com disco criptografado por uma chave KMS própria (CMK), e criptografia EBS por padrão na conta.
# terraform init && terraform plan    (apply cria recursos com custo: destrua no mesmo dia)
terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
}

provider "aws" {
  region = var.region
  default_tags { tags = { Projeto = "lab-sre", Modulo = "16" } }
}

variable "region" {
  type    = string
  default = "us-east-1"
}

# Chave KMS gerenciada por você (CMK): rotação anual automática, e o acesso é controlado pela key policy.
resource "aws_kms_key" "ebs" {
  description             = "Lab SRE - criptografia de discos EBS"
  enable_key_rotation     = true
  deletion_window_in_days = 7
}

resource "aws_kms_alias" "ebs" {
  name          = "alias/lab-sre-ebs"
  target_key_id = aws_kms_key.ebs.key_id
}

# Na região inteira: todo disco EBS novo nasce criptografado, com a chave acima.
resource "aws_ebs_encryption_by_default" "on" {
  enabled = true
}

resource "aws_ebs_default_kms_key" "padrao" {
  key_arn = aws_kms_key.ebs.arn
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical (dona das imagens oficiais do Ubuntu)
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "aws_instance" "app" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = "t3.micro"

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
    kms_key_id  = aws_kms_key.ebs.arn
  }

  metadata_options {
    http_tokens = "required" # IMDSv2 obrigatório: bloqueia o roubo de credenciais via SSRF
  }

  tags = { Name = "lab-ec2-criptografada" }
}

output "volume_criptografado" {
  value = aws_instance.app.root_block_device[0].encrypted
}
