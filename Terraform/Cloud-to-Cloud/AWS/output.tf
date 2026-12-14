
output "vyos_public_ip" {
  value = aws_instance.vyos.public_ip
}

output "ssh_command_for_vyos" {
  value = "ssh -i ${var.private_key_path} vyos@${aws_instance.vyos.public_ip}"
}

output "ssh_command_for_amazon_ec2" {
  value = "ssh -i ${var.private_key_path} ec2-user@${aws_instance.amazon_ec2_instance.public_ip}"
}
