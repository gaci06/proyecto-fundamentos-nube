# Valores del entorno. Se sube al repo a propósito: aquí NO va ningún secreto
# (IDs, IP públicas y claves SSH públicas). Las contraseñas las genera Terraform.

subscription_id = "f4b66d82-e93d-4be4-bebc-2f8d71106d49"

# Cada miembro añade su IP pública por pull request (curl https://api.ipify.org).
allowed_ips = {
  gonzalo     = "81.33.99.123"
  gonzalo_uax = "213.27.198.106" # wifi de la UAX (la misma que la de David)
  david       = "213.27.198.106"
  enrique     = "83.38.220.56"
}

# Subir en 1 para rotar las contraseñas de PostgreSQL (se escriben en PostgreSQL y Key Vault).
# 2: el primer apply no pudo guardar los secretos en Key Vault.
password_version = 2

group_member_object_ids = [
  "2a29d66b-5dea-4d38-8b48-cfcb0195da7d", # Gonzalo
  "ccbb6365-7057-43d9-ab77-e29b8f598c85", # David
  "1cccc8e3-3862-4aff-a2a2-584e9afc60c8", # Enrique
]

# Claves públicas (cat ~/.ssh/id_ed25519.pub). Cada miembro añade la suya por PR.
ssh_public_keys = [
  "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHmayYzeUuOTv9SQQWb0SQuRXwDQnriYrJ2F9z3RwPVP", # Gonzalo
  "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILFTQ302SvqeyZ2mOLWF4WfFNGHYlONK5cFZY/pp7m33", # David
  "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFwG4xF/+mnyD9qBgLkAdbE+JHQuDAbeSyKzDdie452s", # Enrique
]
