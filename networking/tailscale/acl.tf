variable "tailscale_acl" {
  type      = string
  sensitive = true
}

resource "tailscale_acl" "this" {
  acl = var.tailscale_acl

  lifecycle {
    prevent_destroy = true
  }
}
