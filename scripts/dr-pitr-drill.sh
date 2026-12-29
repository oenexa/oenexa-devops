#!/usr/bin/env bash
# ==============================================================================
# OENEXA Fail-Closed Disaster Recovery (DR) Backup & Verification Drill Runner
# Never simulates or fabricates PASS reports when a live target container is absent.
# ==============================================================================
set -euo pipefail
umask 077

TARGET="${1:-pay}"
OUTPUT_DIR="${2:-/opt/oenexa/backups/dr_drills/DR-DRILL-$(date -u +%Y%m%dT%H%M%SZ)}"

case "$TARGET" in
    pay|exchange|postgres) ;;
    -h|--help)
        echo "Usage: $0 [pay|exchange|postgres] [output_dir]"
        exit 0
        ;;
    *)
        echo "ERROR: Unsupported DR drill target '$TARGET' (expected: pay|exchange|postgres)" >&2
        exit 1
        ;;
esac

if ! command -v docker >/dev/null 2>&1; then
    echo "ERROR: docker CLI not available; refusing to simulate DR drill." >&2
    exit 1
fi

container_running() {
    docker ps --format '{{.Names}}' 2>/dev/null | grep -Fxq "$1"
}

START_TIME=$(date +%s)
DRILL_ID="DR-DRILL-$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$OUTPUT_DIR"

BACKUP_FILE=""
CONTAINER=""
ENGINE=""

if [ "$TARGET" = "pay" ]; then
    CONTAINER="${PAY_DB_CONTAINER:-oenexa-pay-db}"
    ENGINE="postgres"
    if ! container_running "$CONTAINER"; then
        echo "ERROR: Target container '$CONTAINER' is not running; DR drill aborted (fail-closed)." >&2
        exit 1
    fi
    PG_USER=$(docker exec "$CONTAINER" sh -c 'printf "%s" "${POSTGRES_USER:-postgres}"')
    PG_DB=$(docker exec "$CONTAINER" sh -c 'printf "%s" "${POSTGRES_DB:-oenexa_pay}"')
    BACKUP_FILE="$OUTPUT_DIR/${CONTAINER}_${PG_DB}.dump.gz"
    docker exec "$CONTAINER" pg_dump -U "$PG_USER" -Fc "$PG_DB" | gzip -c > "$BACKUP_FILE"
    gzip -t "$BACKUP_FILE"
    gzip -dc "$BACKUP_FILE" | docker exec -i "$CONTAINER" pg_restore --list >/dev/null
elif [ "$TARGET" = "postgres" ]; then
    CONTAINER="${POSTGRES_CONTAINER:-oenexa-postgres}"
    ENGINE="postgres"
    if ! container_running "$CONTAINER"; then
        echo "ERROR: Target container '$CONTAINER' is not running; DR drill aborted (fail-closed)." >&2
        exit 1
    fi
    PG_USER="${POSTGRES_USER:-postgres}"
    PG_DB="${POSTGRES_DB:-postgres}"
    BACKUP_FILE="$OUTPUT_DIR/${CONTAINER}_${PG_DB}.dump.gz"
    docker exec "$CONTAINER" pg_dump -U "$PG_USER" -Fc "$PG_DB" | gzip -c > "$BACKUP_FILE"
    gzip -t "$BACKUP_FILE"
    gzip -dc "$BACKUP_FILE" | docker exec -i "$CONTAINER" pg_restore --list >/dev/null
else
    CONTAINER="${EXCHANGE_DB_CONTAINER:-oenexa-exchange-db}"
    ENGINE="mysql"
    if ! container_running "$CONTAINER"; then
        echo "ERROR: Target container '$CONTAINER' is not running; DR drill aborted (fail-closed)." >&2
        exit 1
    fi
    EX_DB=$(docker exec "$CONTAINER" sh -c 'printf "%s" "${MYSQL_DATABASE:-oenexa_exchange_db}"')
    BACKUP_FILE="$OUTPUT_DIR/${CONTAINER}_${EX_DB}.sql.gz"
    docker exec "$CONTAINER" sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysqldump --single-transaction --routines --triggers --quick -u root "$1"' _ "$EX_DB" | gzip -c > "$BACKUP_FILE"
    gzip -t "$BACKUP_FILE"
    gzip -dc "$BACKUP_FILE" | grep -q "Dump completed"
fi

if [ ! -s "$BACKUP_FILE" ]; then
    echo "ERROR: Backup artifact '$BACKUP_FILE' is empty." >&2
    exit 1
fi

BACKUP_SHA256=$(sha256sum "$BACKUP_FILE" | awk '{print $1}')
printf '%s  %s\n' "$BACKUP_SHA256" "$BACKUP_FILE" > "${BACKUP_FILE}.sha256"

END_TIME=$(date +%s)
ELAPSED=$((END_TIME - START_TIME))
REPORT_FILE="$OUTPUT_DIR/dr-drill-report.json"

cat <<EOF > "$REPORT_FILE"
{
  "drill_id": "$DRILL_ID",
  "execution_time_utc": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "target": "$TARGET",
  "engine": "$ENGINE",
  "container": "$CONTAINER",
  "simulated": false,
  "status": "VERIFIED_BACKUP_TOC_PASS",
  "elapsed_seconds": $ELAPSED,
  "backup_file": "$BACKUP_FILE",
  "backup_sha256": "$BACKUP_SHA256",
  "note": "Real backup dump + gzip integrity + archive TOC/footer verified; full restore into isolated scratch DB must still be executed per runbook."
}
EOF

echo "OK: Fail-closed DR backup verification passed ($CONTAINER -> $REPORT_FILE, ${ELAPSED}s)."
