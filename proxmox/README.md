# Proxmox cluster

This Terragrunt unit uses the `proxmox` schema in the shared PostgreSQL backend. It connects through `https://nl-pve-01:8006/` with the SOPS-encrypted `terraform@pve!tofu` audit token. The token can import and plan, but cannot change guests.

Run from a host that can reach the cluster, resolve `nl-pve-01` to `10.0.2.1`, and trust the Proxmox cluster CA (`/etc/pve/pve-root-ca.pem`, retrieved over trusted SSH or via the console). On Linux, add that CA to the runner trust store or use a CA bundle that includes it via `SSL_CERT_FILE`. Native macOS OpenTofu uses Keychain trust for the Proxmox API.

```sh
terragrunt run -- init -input=false
terragrunt run -- plan -input=false -detailed-exitcode
```

## Adoption baseline

- `nl-pve-01/104` (`powermaster`): imported in place. The pinned provider's importer records the container ID but does not populate `vm_id` or the deprecated `timeout_start`; ignore those import-only diffs. The source template is not reported by Proxmox. Container timezone remains host-managed because the provider has no timezone argument. USB passthrough uses the existing node-local device path.
- QEMU guests `100`, `101`, and `102`: each uses direct PCI passthrough. Review provider readback and token write requirements before adopting; converting those devices to named PCI mappings is a separate change.
- Host networking, storage, and quorum settings are not managed by this unit yet.
