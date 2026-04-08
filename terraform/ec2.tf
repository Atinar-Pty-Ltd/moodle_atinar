# ── AMI: Ubuntu 24.04 LTS (ap-southeast-2) ───────────────────────────────────
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# ── Elastic IP (created first so we can bake wwwroot into config.php) ─────────
resource "aws_eip" "moodle" {
  domain = "vpc"
  tags   = { Name = "moodle-eip" }
}

# ── EC2 Instance ──────────────────────────────────────────────────────────────
resource "aws_instance" "moodle" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.moodle.id]
  key_name               = var.key_name

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size_gb
    delete_on_termination = true
    encrypted             = true
  }

  user_data = templatefile("${path.module}/user_data.sh", {
    db_name      = var.db_name
    db_user      = var.db_user
    db_password  = var.db_password
    admin_user   = var.moodle_admin_user
    admin_pass   = var.moodle_admin_password
    admin_email  = var.moodle_admin_email
    public_ip    = aws_eip.moodle.public_ip
    github_repo  = var.github_repo
    github_branch = var.github_branch
    github_token = var.github_token
  })

  # Replace the instance if user_data changes (re-runs bootstrap)
  user_data_replace_on_change = false

  tags = { Name = "moodle-server" }
}

# ── Associate EIP with Instance ───────────────────────────────────────────────
resource "aws_eip_association" "moodle" {
  instance_id   = aws_instance.moodle.id
  allocation_id = aws_eip.moodle.id
}
