include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  extra_arguments "proxmox_credentials" {
    commands = ["import", "plan", "apply", "refresh"]

    env_vars = {
      PROXMOX_VE_API_TOKEN = yamldecode(sops_decrypt_file("secrets.enc.yaml")).api_token
    }
  }
}
