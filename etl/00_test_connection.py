#!/usr/bin/env python3
"""Read .env, connect, and verify the three PowerPulse schemas."""
from common import connect


def main():
    with connect() as conn:
        version = conn.execute("SHOW server_version").fetchone()[0]
        schemas = [row[0] for row in conn.execute("""
            SELECT schema_name
            FROM information_schema.schemata
            WHERE schema_name IN
                ('project_staging', 'project_dw', 'project_reporting')
            ORDER BY schema_name
        """)]
    print(f"PostgreSQL server version: {version}")
    print("PowerPulse schemas: " + ", ".join(schemas))
    if len(schemas) != 3:
        raise SystemExit("Setup is incomplete: one or more project schemas are missing.")
    print("PASS: connection and required schemas verified (password not displayed).")


if __name__ == "__main__":
    main()
