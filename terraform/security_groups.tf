resource "aws_security_group" "moodle" {
  name        = "moodle-sg"
  description = "Moodle LMS - allow HTTP and SSH inbound"
  vpc_id      = aws_vpc.main.id

  # SSH — restrict this to your IP in production
  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # HTTP
  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # All outbound (needed for apt-get, git clone, Moodle emails, etc.)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "moodle-sg" }
}
