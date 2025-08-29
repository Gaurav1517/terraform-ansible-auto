variable "project_name"             { type = string }
variable "public_subnet_ids"        { type = list(string) }
variable "controller_sg_id"         { type = string }
variable "app_sg_id"                { type = string }
variable "key_name"                 { type = string }
variable "controller_instance_type" { type = string }
variable "app_instance_type"        { type = string }
variable "root_volume_size_gb"      { type = number }
