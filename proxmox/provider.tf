terraform {
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.125.1"
    }
  }
}

provider "proxmox" {
  endpoint = "https://nl-pve-01:8006/"
}
