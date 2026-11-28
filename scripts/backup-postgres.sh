#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP_DIR="${BACKUP_DIR:-${ROOT_DIR}/backups/postgres}"
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
BACKUP_FILE="${BACKUP_DIR}/social-video-${TIMESTAMP}.dump"

mkdir -p "${BACKUP_DIR}"

echo "Creating PostgreSQL backup: ${BACKUP_FILE}"
docker compose -f "${ROOT_DIR}/docker-compose.yml" exec -T postgres sh -ceu '
  PGPASSWORD="$(cat /run/secrets/postgres_password)" \
    pg_dump \
      --username="${POSTGRES_USER:-social_video}" \
      --dbname="${POSTGRES_DB:-social_video}" \
      --format=custom \
      --no-owner \
      --no-privileges
' > "${BACKUP_FILE}"

if [[ ! -s "${BACKUP_FILE}" ]]; then
  rm -f "${BACKUP_FILE}"
  echo "Backup failed: dump file is empty" >&2
  exit 1
fi

sha256sum "${BACKUP_FILE}" | tee "${BACKUP_FILE}.sha256"
echo "Backup complete. Keep the dump and checksum in protected storage; never commit them."
