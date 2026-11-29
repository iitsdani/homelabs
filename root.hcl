# Shared OpenTofu state backend configuration.
#
# The connection string is stored encrypted in `tofu-secrets.enc.yaml` at the
# repository root, under the `pg_conn_str` key. Each Terragrunt unit gets its
# own schema, named after its path relative to the repo root, in the same
# Postgres database.
locals {
  tofu_secrets = yamldecode(sops_decrypt_file("${get_repo_root()}/tofu-secrets.enc.yaml"))
  unit_path    = trimprefix(get_terragrunt_dir(), "${get_repo_root()}/")
  schema_name  = replace(local.unit_path, "/[^a-zA-Z0-9_]/", "_")
}

generate "backend" {
  path      = "backend.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF
terraform {
  backend "pg" {
    conn_str    = "${local.tofu_secrets.pg_conn_str}"
    schema_name = "${local.schema_name}"
  }
}
EOF
}
