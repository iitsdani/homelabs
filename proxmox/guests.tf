resource "proxmox_virtual_environment_container" "powermaster" {
  node_name     = "nl-pve-01"
  vm_id         = 104
  description   = "PowerMaster+ Local 1.2.3 | UI http://10.0.1.21:3052/local/ | USB 0764:0601 serial 320203FQ30000023 | Host notes /root/powermaster-migration/README.txt\n"
  started       = true
  start_on_boot = true
  unprivileged  = true

  console {
    enabled   = true
    type      = "tty"
    tty_count = 2
  }

  cpu {
    architecture = "amd64"
    cores        = 2
  }

  memory {
    dedicated = 1024
    swap      = 256
  }

  disk {
    datastore_id = "local-lvm"
    size         = 8
  }

  device_passthrough {
    path = "/dev/bus/usb/003/002"
    uid  = 0
    gid  = 0
    mode = "0660"
  }

  initialization {
    hostname = "powermaster"

    dns {
      servers = ["10.0.0.1"]
    }

    ip_config {
      ipv4 {
        address = "10.0.1.21/16"
        gateway = "10.0.0.1"
      }
    }
  }

  network_interface {
    name        = "eth0"
    bridge      = "vmbr0"
    mac_address = "BC:24:11:89:C2:E2"
  }

  operating_system {
    type             = "debian"
    template_file_id = "local:vztmpl/debian-12-standard_12.12-1_amd64.tar.zst"
  }

  startup {
    order      = 1
    up_delay   = 30
    down_delay = 60
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      operating_system[0].template_file_id,
      timeout_start,
      vm_id,
    ]
  }
}
