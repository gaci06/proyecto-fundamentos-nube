# Proyecto Fundamentos + Nube

ETL de viajes de bici compartida (enero 2025 – junio 2026) que se ejecuta en Azure y carga los datos en
PostgreSQL Flexible, sobre la que se hace limpieza, análisis exploratorio y predicción del 2.º semestre de 2026.

Proyecto común de las asignaturas *Fundamentos de la ciencia de datos* e *Infraestructuras y Servicios en la Nube*.

## Estructura

| Carpeta | Contenido |
| --- | --- |
| `src/etl/` | ETL BIXI (`uv run etl --month AAAA-MM`) y scripts `eda`/`predict` |
| `sql/` | Esquema PostgreSQL y permisos mínimos del usuario ETL |
| `tests/` | Tests de extracción, transformación y carga |
| `terraform/` | Infraestructura de Azure |
| `.github/workflows/` | Pipelines de GitHub Actions |

## Requisitos

- [uv](https://docs.astral.sh/uv/)
- Terraform, Azure CLI y Docker (instrucciones para WSL y macOS: pendiente)

## Uso en local

```bash
uv sync
uv run pytest
```

## Preparar PostgreSQL

Conecta como administrador y crea las tablas y el usuario de ingesta. El esquema
no contiene contrasenas; el script de roles lee `ETL_DB_PASSWORD` del entorno:

```bash
psql -v ON_ERROR_STOP=1 -f sql/schema.sql
ETL_DB_PASSWORD='<secreto de Key Vault>' psql -v ON_ERROR_STOP=1 -f sql/create_etl_role.sql
```

La ETL necesita `PGHOST`, `PGDATABASE`, `PGUSER=etl_user` y `PGPASSWORD`, además de
`AZURE_STORAGE_ACCOUNT_NAME`. La autenticación de Blob usa `DefaultAzureCredential`
(identidad administrada en la VM). PostgreSQL exige SSL por defecto.

## Ingesta y análisis

La fuente oficial publica ZIP anuales. La ETL solo carga un mes cada vez y aplica
el corte con la fecha local de Montreal:

```bash
uv run etl --month 2025-01 --source-path /ruta/DonneesOuvertes2025.zip
uv run etl --month 2025-01 --from-blob
uv run eda --output-dir reports
uv run predict --output-dir reports
```

La primera forma guarda en `raw` el ZIP original inmutable y una partición mensual;
la recarga `--from-blob` no vuelve a descargar el fichero. EDA y predicción consultan
PostgreSQL y generan informes y gráficas en `reports/`: conteo por mes, promedios
diarios por día de semana (incluyendo días sin viajes), percentiles de duración,
calidad y descartes por motivo, estaciones y flujos entre distritos. También genera
`cleaning_decisions.md`, que explica qué filas se excluyen solo de los análisis de
duración. La predicción compara el método por volumen con la media simple
de ratios mensuales. 
La caché del ZIP se guarda en `~/.cache/bixi-etl` (configurable con
`BIXI_CACHE_DIR`); para mantenerla entre ejecuciones en Docker hay que montar ese
directorio como volumen persistente.

## Forma de trabajar

- `main` está protegida: todo cambio entra por rama y pull request, con la revisión de otro miembro del grupo.
- Ningún secreto en el repositorio: contraseñas en Key Vault, autenticación con identidades gestionadas y OIDC.
- La infraestructura solo se despliega desde el pipeline.
