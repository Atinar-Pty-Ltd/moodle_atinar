output "moodle_url" {
  description = "URL to access the Moodle LMS"
  value       = "http://${aws_eip.moodle.public_ip}"
}

output "moodle_admin_url" {
  description = "Moodle site admin panel URL"
  value       = "http://${aws_eip.moodle.public_ip}/admin"
}

output "ssh_command" {
  description = "SSH command to connect to the server"
  value       = "ssh -i ${var.key_name}.pem ubuntu@${aws_eip.moodle.public_ip}"
}

output "public_ip" {
  description = "Public Elastic IP address of the Moodle server"
  value       = aws_eip.moodle.public_ip
}

output "install_log" {
  description = "Command to tail the bootstrap log on the server"
  value       = "ssh -i ${var.key_name}.pem ubuntu@${aws_eip.moodle.public_ip} 'tail -f /var/log/moodle-install.log'"
}
