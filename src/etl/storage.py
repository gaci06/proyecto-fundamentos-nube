"""Acceso a Blob Storage con la identidad disponible en el entorno."""

import os
from pathlib import Path

from azure.identity import DefaultAzureCredential
from azure.storage.blob import BlobServiceClient


class BlobStore:
    def __init__(self) -> None:
        account_name = os.environ["AZURE_STORAGE_ACCOUNT_NAME"]
        service = BlobServiceClient(
            account_url=f"https://{account_name}.blob.core.windows.net",
            credential=DefaultAzureCredential(),
        )
        self.raw = service.get_container_client("raw")
        self.intermediate = service.get_container_client("intermediate")

    def exists(self, container: str, name: str) -> bool:
        client = self._container(container).get_blob_client(name)
        return client.exists()

    def upload(self, container: str, name: str, path: Path, *, overwrite: bool) -> None:
        client = self._container(container).get_blob_client(name)
        with path.open("rb") as source:
            client.upload_blob(source, overwrite=overwrite, max_concurrency=2)

    def download(self, container: str, name: str, path: Path) -> None:
        client = self._container(container).get_blob_client(name)
        with path.open("wb") as target:
            downloader = client.download_blob(max_concurrency=2)
            for block in downloader.chunks():
                target.write(block)

    def _container(self, name: str):
        if name == "raw":
            return self.raw
        if name == "intermediate":
            return self.intermediate
        raise ValueError(f"Contenedor no contemplado: {name}")
