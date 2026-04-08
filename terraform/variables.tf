variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "ap-southeast-2"
}

variable "instance_type" {
  description = "EC2 instance type. t3.micro (~AUD 13/mo) is the default for budget deployments."
  type        = string
  default     = "t3.micro"
}

variable "root_volume_size_gb" {
  description = "Root EBS volume size in GB (holds OS + Moodle code + moodledata)"
  type        = number
  default     = 20
}

variable "key_name" {
  description = "Name of an existing EC2 key pair in ap-southeast-2 for SSH access"
  type        = string
}

# ── Database ──────────────────────────────────────────────────────────────────

variable "db_name" {
  description = "PostgreSQL database name"
  type        = string
  default     = "moodle"
}

variable "db_user" {
  description = "PostgreSQL database username"
  type        = string
  default     = "moodle"
}

variable "db_password" {
  description = "PostgreSQL database password (min 16 chars recommended)"
  type        = string
  sensitive   = true
}

# ── Moodle admin ─────────────────────────────────────────────────────────────

variable "moodle_admin_user" {
  description = "Moodle site administrator username"
  type        = string
  default     = "admin"
}

variable "moodle_admin_password" {
  description = "Moodle site administrator password (min 8 chars, must include upper, lower, digit, symbol)"
  type        = string
  sensitive   = true
}

variable "moodle_admin_email" {
  description = "Moodle site administrator email address"
  type        = string
}

# ── GitHub ────────────────────────────────────────────────────────────────────

variable "github_repo" {
  description = "GitHub repository (owner/repo) containing the Moodle code"
  type        = string
  default     = "Atinar-Pty-Ltd/moodle_atinar"
}

variable "github_branch" {
  description = "Git branch to deploy"
  type        = string
  default     = "claude/deploy-lms-aws-app-zYK5k"
}

variable "github_token" {
  description = "GitHub Personal Access Token for private repo clone (leave empty for public repos)"
  type        = string
  sensitive   = true
  default     = ""
}
