variable "project" {
  type = string
}

variable "region" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "db_sg_id" {
  type = string
}

variable "skip_final_snapshot" {
  type = bool
}
