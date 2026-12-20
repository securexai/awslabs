# Modules

Reusable Terraform modules shared by stacks. None exist yet.

- One directory per module, `modules/<name>/`, with `main.tf`, `variables.tf`, `outputs.tf` and `versions.tf`.
- A module declares `required_providers` but never configures a provider or a backend. The calling stack does.
- Add a module when a second stack needs the same resources. Until then, keep the resources in the stack.
