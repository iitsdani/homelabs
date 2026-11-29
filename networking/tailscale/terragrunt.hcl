include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  secrets = yamldecode(sops_decrypt_file("secrets.enc.yaml"))
  policy  = yamldecode(sops_decrypt_file("policy.enc.yaml")).policy
}

inputs = {
  tailscale_oauth_client_id     = local.secrets.tailscale_oauth_client_id
  tailscale_oauth_client_secret = local.secrets.tailscale_oauth_client_secret
  tailscale_acl                 = local.policy
}
