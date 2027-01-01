#!/usr/bin/env bash
set -euo pipefail

# Nightly encrypted PostgreSQL backup to private S3 backups/ prefix.
# Usage:
#   ./backup.sh            # executes dump, encrypts, and uploads to S3
#   ./backup.sh --dry-run  # validates config and prints planned steps without secrets

DRY_RUN=false
if [ "${1:-}" = "--dry-run" ]; then
  DRY_RUN=true
fi

ENV_FILE="${ENV_FILE:-/opt/myverse/.env}"
PASSPHRASE_FILE="${PASSPHRASE_FILE:-/opt/myverse/.backup_passphrase}"

if [ "$DRY_RUN" = false ]; then
  set -a
  # shellcheck disable=SC1090
  source "$ENV_FILE"
  set +a
fi

DB_URL="${DATABASE_URL_UNPOOLED:-${DATABASE_URL:-}}"
BUCKET="${S3_VAULT_BUCKET:-}"
REGION="${AWS_REGION:-ap-south-1}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT_FILE="/tmp/myverse-${STAMP}.sql.gz.enc"
S3_TARGET="s3://${BUCKET}/backups/myverse-${STAMP}.sql.gz.enc"

cleanup() {
  rm -f "$OUT_FILE"
}
trap cleanup EXIT

if [ "$DRY_RUN" = true ]; then
  echo "[dry-run] Would dump DATABASE_URL_UNPOOLED via pg_dump, compress with gzip, encrypt with AES-256-CBC (PBKDF2)"
  echo "[dry-run] Target object: s3://<S3_VAULT_BUCKET>/backups/myverse-${STAMP}.sql.gz.enc (region: ${REGION}, SSE: AES256)"
  echo "[dry-run] Would remove temporary file on exit"
  exit 0
fi

if [ -z "$DB_URL" ]; then
  echo "Missing DATABASE_URL_UNPOOLED (or DATABASE_URL)" >&2
  exit 1
fi
if [ -z "$BUCKET" ]; then
  echo "Missing S3_VAULT_BUCKET" >&2
  exit 1
fi
if [ ! -f "$PASSPHRASE_FILE" ]; then
  echo "Missing backup passphrase file: $PASSPHRASE_FILE" >&2
  exit 1
fi

pg_dump --no-owner --no-privileges "$DB_URL" \
  | gzip -9 \
  | openssl enc -aes-256-cbc -pbkdf2 -salt -pass "file:${PASSPHRASE_FILE}" -out "$OUT_FILE"

aws s3 cp "$OUT_FILE" "$S3_TARGET" --region "$REGION" --sse AES256 --only-show-errors
echo "Backup uploaded successfully: myverse-${STAMP}.sql.gz.enc"
