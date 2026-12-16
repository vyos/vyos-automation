# Read-only lookups.

# Public IP of the machine running Terraform; used to restrict SSH to VyOS.
# Only queried when var.ssh_allowed_cidr is not set.
data "http" "my_public_ip" {
  count = var.ssh_allowed_cidr == null ? 1 : 0

  url = "https://api.ipify.org"

  lifecycle {
    postcondition {
      condition     = self.status_code == 200 && can(cidrhost("${chomp(self.response_body)}/32", 0))
      error_message = "Could not detect your public IP address. Set ssh_allowed_cidr manually."
    }
  }
}


