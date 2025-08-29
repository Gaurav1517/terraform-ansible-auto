output "controller_public_ip" {
  value = module.ec2.controller_public_ip
}

output "app_public_ip" {
  value = module.ec2.app_public_ip
}

output "private_key_path" {
  value       = module.keypair.private_key_path
  description = "Private key path on your local machine"
}

output "ansible_ssh_command" {
  value = "ssh -i ${module.keypair.private_key_path} ubuntu@${module.ec2.controller_public_ip}"
}
