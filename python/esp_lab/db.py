"""SQL Server connection helper (pyodbc)."""
from __future__ import annotations

import pyodbc

from .config import env


def connection_string() -> str:
    return (
        f"DRIVER={{{env('DB_DRIVER', 'ODBC Driver 18 for SQL Server')}}};"
        f"SERVER={env('DB_SERVER', 'localhost,1433')};"
        f"DATABASE={env('DB_NAME', 'EspLab')};"
        f"UID={env('DB_USER', 'sa')};PWD={env('DB_PASSWORD')};"
        "TrustServerCertificate=yes;Encrypt=yes;"
    )


def connect() -> pyodbc.Connection:
    return pyodbc.connect(connection_string(), timeout=5)
