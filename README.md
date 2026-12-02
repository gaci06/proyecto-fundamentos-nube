# Proyecto Fundamentos + Nube

ETL de viajes de bici compartida (enero 2025 – junio 2026) que se ejecuta en Azure y carga los datos en
PostgreSQL Flexible, sobre la que se hace limpieza, análisis exploratorio y predicción del 2.º semestre de 2026.

Proyecto común de las asignaturas *Fundamentos de la ciencia de datos* e *Infraestructuras y Servicios en la Nube*.

## Estructura

| Carpeta | Contenido |
| --- | --- |
| `src/etl/` | Código de la ETL (`uv run etl`) |
| `tests/` | Tests de la ETL, que ejecuta el pipeline en cada pull request |
| `terraform/` | Infraestructura de Azure |
| `.github/workflows/` | Pipelines de GitHub Actions |

## Requisitos

- [uv](https://docs.astral.sh/uv/)
- Terraform, Azure CLI y Docker (instrucciones para WSL y macOS: pendiente)

## Uso en local

```bash
uv sync
uv run pytest
uv run etl
```

## Forma de trabajar

- `main` está protegida: todo cambio entra por rama y pull request, con la revisión de otro miembro del grupo.
- Ningún secreto en el repositorio: contraseñas en Key Vault, autenticación con identidades gestionadas y OIDC.
- La infraestructura solo se despliega desde el pipeline.
