# ViralBoost staging runbook

This runbook validates the private source-to-render path before any provider connector is enabled. It assumes a private host with Docker Compose, persistent volumes, and deployment secrets under the owner’s control.

## 1. Prepare secrets and model assets

Create a deployment-only `.env` file from the operator’s secret manager. Do not commit it. At minimum, the Compose stack needs `POSTGRES_PASSWORD`, `REDIS_PASSWORD`, `MINIO_ACCESS_KEY`, `MINIO_SECRET_KEY`, and a 32-character `ENCRYPTION_KEY`. Provider client credentials remain disabled until the first official connector is certified.

Place the approved Whisper model at `./models/ggml-base.en.bin`. The processor image builds the Whisper executable and installs PySceneDetect, but the model is intentionally supplied as a versioned deployment asset rather than downloaded implicitly during a build.

## 2. Start the private stack and migrate

```sh
docker compose build processor api
docker compose up -d postgres redis minio processor api
docker compose exec api npm run db:migrate:deploy
```

Prisma is the single schema authority for fresh staging. The Postgres service no longer runs the legacy `scripts/init-db.sql` bootstrap, which described a different schema and would collide with Prisma tables and enums. Existing databases must be backed up and reconciled separately; do not point this baseline at an unreviewed legacy volume.

The active processor is the `processor` service under `workers/processor`. The older `ffmpeg-worker` service remains available for its separate legacy contract and should not be treated as a substitute for the current BullMQ recipe renderer.

## 3. Back up and rehearse restore

Before destructive staging resets or migration experiments, create a custom-format dump and checksum:

```sh
./scripts/backup-postgres.sh
```

To rehearse recovery on a disposable staging database, verify the dump and run the confirmation-gated restore. The script stops API, processor, and web consumers, restores database objects, and restarts them even when restore fails:

```sh
CONFIRM_RESTORE=YES ./scripts/restore-postgres.sh ./backups/postgres/social-video-<timestamp>.dump
```

Keep dumps and checksums in protected operator storage. They are ignored by Git and must never be uploaded to the repository or exposed in logs.

## 4. Run readiness checks

For the repeatable fail-closed infrastructure gate, run from the repository root:

```sh
./scripts/verify-staging.sh
```

It validates Compose configuration, builds and starts the required services, applies versioned migrations, creates the private bucket if absent, waits for API/processor readiness, runs processor preflight, and writes non-secret status evidence under `backups/staging-evidence/`. It does not upload media or publish content.

For manual investigation, use:

```sh
docker compose exec processor npm run ensure:minio-bucket
docker compose exec processor npm run verify:staging-preflight
docker compose ps
docker compose logs --tail=200 processor api
```

The bucket bootstrap is idempotent and is required on a clean MinIO volume because processor readiness checks the configured bucket. The preflight must then report healthy for PostgreSQL, Redis, MinIO, FFmpeg, FFprobe, Python, PySceneDetect, Whisper, and the model file. A red result is a release blocker; do not bypass it with mocked credentials.

## 5. Execute the private vertical slice

Using an invited staging workspace, verify this sequence:

1. Upload one permitted source file into private storage.
2. Wait for source processing and verified transcript/scene artifacts.
3. Generate at least three clip candidates and accept independent platform recipes.
4. Queue private batch renders.
5. Confirm status transitions `queued → rendering → ready` through `GET /api/v1/growth/clip-batches/:videoId/status`.
6. Confirm each artifact’s `batchItemId`, revision, source lineage, signed preview, and workspace isolation.
7. Force one queue failure and verify retrying failed items does not requeue ready items.
8. Review the artifact privately; confirm no publish action occurs during rendering or review.

Record request IDs, queue job IDs, variant IDs, timestamps, and failure/recovery evidence in the release ledger. This slice is not complete until it has been exercised with real media on the target staging host.

## 6. Exit criteria

Staging remains blocked until the vertical slice passes, backups and restore are tested, signed previews are reachable from an authorized device, and one official provider connector is separately certified with creator approval, idempotency, reconciliation, and revocation coverage.
