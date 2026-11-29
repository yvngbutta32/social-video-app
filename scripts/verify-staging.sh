#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE=(docker compose -f "${ROOT_DIR}/docker-compose.yml")
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
EVIDENCE_DIR="${EVIDENCE_DIR:-${ROOT_DIR}/backups/staging-evidence/${TIMESTAMP}}"
WAIT_ATTEMPTS="${WAIT_ATTEMPTS:-30}"
WAIT_SECONDS="${WAIT_SECONDS:-2}"

mkdir -p "${EVIDENCE_DIR}"

wait_for_endpoint() {
  local service="$1"
  local port="$2"
  local path="$3"
  local attempt

  for ((attempt = 1; attempt <= WAIT_ATTEMPTS; attempt += 1)); do
    if "${COMPOSE[@]}" exec -T "${service}" node -e "fetch('http://127.0.0.1:${port}${path}').then((response) => process.exit(response.ok ? 0 : 1)).catch(() => process.exit(1))" >/dev/null 2>&1; then
      return 0
    fi
    sleep "${WAIT_SECONDS}"
  done

  echo "Timed out waiting for ${service}${path}" >&2
  return 1
}

capture_state() {
  "${COMPOSE[@]}" ps > "${EVIDENCE_DIR}/compose-ps.txt" || true
  "${COMPOSE[@]}" logs --tail=200 processor api > "${EVIDENCE_DIR}/application-logs.txt" || true
}

trap capture_state EXIT

echo "Validating Compose configuration..."
"${COMPOSE[@]}" config --quiet

echo "Starting staging dependencies and application services..."
"${COMPOSE[@]}" up -d --build postgres redis minio processor api

echo "Waiting for API and processor liveness..."
wait_for_endpoint api 3000 /health
wait_for_endpoint processor 3003 /live

echo "Applying versioned Prisma migrations..."
"${COMPOSE[@]}" exec -T api npm run db:migrate:deploy

echo "Ensuring the private MinIO bucket exists..."
"${COMPOSE[@]}" exec -T processor npm run ensure:minio-bucket

echo "Waiting for dependency readiness..."
wait_for_endpoint api 3000 /ready
wait_for_endpoint processor 3003 /ready

echo "Running processor preflight..."
"${COMPOSE[@]}" exec -T processor npm run verify:staging-preflight | tee "${EVIDENCE_DIR}/processor-preflight.json"

echo "Capturing final readiness responses..."
"${COMPOSE[@]}" exec -T api node -e "fetch('http://127.0.0.1:3000/ready').then(async (response) => { console.log(await response.text()); process.exit(response.ok ? 0 : 1); }).catch((error) => { console.error(error.message); process.exit(1); })" | tee "${EVIDENCE_DIR}/api-ready.json"
"${COMPOSE[@]}" exec -T processor node -e "fetch('http://127.0.0.1:3003/ready').then(async (response) => { console.log(await response.text()); process.exit(response.ok ? 0 : 1); }).catch((error) => { console.error(error.message); process.exit(1); })" | tee "${EVIDENCE_DIR}/processor-ready.json"
"${COMPOSE[@]}" ps | tee "${EVIDENCE_DIR}/compose-ps-final.txt"

echo "Staging infrastructure verification passed. Evidence: ${EVIDENCE_DIR}"
