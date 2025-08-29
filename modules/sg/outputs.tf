output "controller_sg_id" {
  value = aws_security_group.controller.id
}

output "app_sg_id" {
  value = aws_security_group.app.id
}
