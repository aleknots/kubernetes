# Módulo 16 — Duas VPCs (APP e DADOS) ligadas por um Transit Gateway (hub-and-spoke).
# Num cliente real, o mesmo TGW recebe a VPN ou o Direct Connect do datacenter.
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

variable "vpcs" {
  description = "VPCs spoke: nome => CIDR (não podem se sobrepor)"
  type        = map(string)
  default = {
    app   = "10.10.0.0/16"
    dados = "10.20.0.0/16"
  }
}

data "aws_availability_zones" "az" {
  state = "available"
}

resource "aws_ec2_transit_gateway" "hub" {
  description                     = "Lab SRE - hub de rede"
  default_route_table_association = "enable"
  default_route_table_propagation = "enable" # cada VPC anexada aprende as rotas das outras
  tags                            = { Name = "lab-tgw" }
}

resource "aws_vpc" "spoke" {
  for_each             = var.vpcs
  cidr_block           = each.value
  enable_dns_hostnames = true
  tags                 = { Name = "lab-vpc-${each.key}" }
}

resource "aws_subnet" "privada" {
  for_each          = var.vpcs
  vpc_id            = aws_vpc.spoke[each.key].id
  cidr_block        = cidrsubnet(each.value, 8, 1) # ex.: 10.10.1.0/24
  availability_zone = data.aws_availability_zones.az.names[0]
  tags              = { Name = "lab-${each.key}-privada" }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "spoke" {
  for_each           = var.vpcs
  transit_gateway_id = aws_ec2_transit_gateway.hub.id
  vpc_id             = aws_vpc.spoke[each.key].id
  subnet_ids         = [aws_subnet.privada[each.key].id]
  tags               = { Name = "lab-attach-${each.key}" }
}

resource "aws_route_table" "privada" {
  for_each = var.vpcs
  vpc_id   = aws_vpc.spoke[each.key].id
  tags     = { Name = "lab-${each.key}-rt" }
}

resource "aws_route_table_association" "privada" {
  for_each       = var.vpcs
  subnet_id      = aws_subnet.privada[each.key].id
  route_table_id = aws_route_table.privada[each.key].id
}

# Em cada VPC: tráfego para a rede 10.0.0.0/8 (as outras VPCs e o datacenter) sai pelo Transit Gateway
resource "aws_route" "para_tgw" {
  for_each               = var.vpcs
  route_table_id         = aws_route_table.privada[each.key].id
  destination_cidr_block = "10.0.0.0/8"
  transit_gateway_id     = aws_ec2_transit_gateway.hub.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.spoke]
}

output "transit_gateway_id" {
  value = aws_ec2_transit_gateway.hub.id
}
