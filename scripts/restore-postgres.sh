#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP_FILE="${1:-}"

if [[ -z "${BACKUP_FILE}" || ! -f "${BACKUP_FILE}" ]]; then
  echo "Usage: CONFIRM_RESTORE=YES $0 /absolute/path/to/backup.dump" >&2
  exit 2
fi

if [[ "${CONFIRM_RESTORE:-}" != "YES" ]]; then
  echo "Refusing restore. This replaces database objects. Re-run with CONFIRM_RESTORE=YES after verifying the backup." >&2
  exit 2
fi

if [[ -f "${BACKUP_FILE}.sha256" ]]; then
  sha256sum --check "${BACKUP_FILE}.sha256"
fi

COMPOSE=(docker compose -f "${ROOT_DIR}/docker-compose.yml")
restart_services() {
  "${COMPOSE[@]}" start postgres api processor web >/dev/null 2>&1 || true
}
trap restart_services EXIT

echo "Stopping application consumers before restore..."
"${COMPOSE[@]}" stop api processor web

echo "Restoring PostgreSQL backup: ${BACKUP_FILE}"
cat "${BACKUP_FILE}" | "${COMPOSE[@]}" exec -T postgres sh -ceu '
  PGPASSWORD="$(cat /run/secrets/postgres_password)" \
    pg_restore \
      --username="${POSTGRES_USER:-social_video}" \
      --dbname="${POSTGRES_DB:-social_video}" \
      --clean \
      --if-exists \
      --no-owner \
      --no-privileges
'
echo "Restore completed; application services are being restarted."
