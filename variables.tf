variable "do_token" {
  description = "DigitalOcean API token for authentication"
  type        = string
  sensitive   = true
  default     = ""

}

variable "ssh_key_fingerprints" {
  type = list(string)
}


