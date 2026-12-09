# Imagen de la ETL. Sin secretos: la contraseña de PostgreSQL llega como variable de
# entorno al arrancar el contenedor (la lee la VM de Key Vault con su identidad) y
# Blob se usa con la identidad gestionada de la VM.

FROM python:3.12-slim

# uv fijado a una versión concreta para que la imagen sea reproducible.
COPY --from=ghcr.io/astral-sh/uv:0.9 /uv /uvx /usr/local/bin/

ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never \
    PATH="/app/.venv/bin:$PATH" \
    BIXI_CACHE_DIR=/cache

WORKDIR /app

# 1) Solo dependencias (capa cacheable mientras no cambie uv.lock).
COPY pyproject.toml uv.lock ./
RUN uv sync --locked --no-dev --no-install-project

# 2) Código del proyecto y SQL (la VM usa sql/ para crear el esquema y el usuario ETL).
COPY README.md ./
COPY src ./src
COPY sql ./sql
RUN uv sync --locked --no-dev

# Usuario sin privilegios.
RUN useradd --create-home --uid 1000 etl \
    && mkdir -p /cache \
    && chown etl:etl /cache
USER etl

# Uso: docker run <imagen> etl --month 2025-01   (también: eda, predict)
CMD ["etl", "--help"]
