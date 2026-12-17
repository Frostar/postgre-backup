# PostgreSQL Backup to S3

A secure Docker container for automated PostgreSQL database backups to S3-compatible storage. The container runs a single backup operation and terminates, making it ideal for scheduled backups via cron or container orchestration.

The image uses PostgreSQL 19 client tools. Upgrade the backup client before upgrading a server: `pg_dump` can read older supported servers, but not a newer major version.

## 🔧 Environment Variables

### ✅ Required Variables

| Variable | Description | Example |
|----------|-------------|---------|
| `PGHOST` | PostgreSQL server hostname/IP | `192.168.1.100` |
| `PGUSER` | PostgreSQL username | `postgres` |
| `PGPASSWORD` | PostgreSQL password | `secret123` |
| `BACKUP_S3_KEY` | S3 access key | `AKIAIOSFODNN7EXAMPLE` |
| `BACKUP_S3_SECRET` | S3 secret key | `wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY` |
| `BACKUP_S3_PATH` | S3 destination path | `s3://my-bucket/backups/` |

### ⚙️ Optional Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `DB_NAME` | - | Specific database to backup (if not set, backs up all databases) |
| `BACKUP_S3_HOST` | `s3.amazonaws.com` | S3-compatible service host |
| `BACKUP_S3_HOST_BUCKET` | `%(bucket)s.s3.amazonaws.com` | S3 host bucket format |
| `BACKUP_NO_SSL` | `false` | Disable SSL for S3 connections |
| `BACKUP_S3_NO_VERSIONING` | `false` | Set to `true` if S3 bucket versioning is disabled (uses timestamped filenames) |
| `TZ` | `UTC` | Timezone for backup timestamps |
| `HEARTBEAT_URL` | - | Uptime Kuma push-monitor URL (`…/api/push/<token>`); pinged with `status=up` after a successful backup, `status=down` on failure |

### 🔐 Secret File Variables (Alternative to Direct Environment Variables)

For enhanced security, use these variables to read credentials from files:

| Variable | Description | Example |
|----------|-------------|---------|
| `PGPASSWORD_FILE` | Path to file containing PostgreSQL password | `/run/secrets/pg_password` |
| `DB_NAME_FILE` | Path to file containing database name | `/run/secrets/db_name` |
| `BACKUP_S3_KEY_FILE` | Path to file containing S3 access key | `/run/secrets/s3_key` |
| `BACKUP_S3_SECRET_FILE` | Path to file containing S3 secret key | `/run/secrets/s3_secret` |

## 🛡️ Security Features

- **Hardened base image**: Built on [Docker Hardened Images](https://docs.docker.com/dhi/) (`dhi.io/alpine-base`), a minimal runtime without a package manager. PostgreSQL client binaries and `libpq` come from the official PostgreSQL image for the same Alpine release. Other libraries and Python use DHI's hardened repository, with stock Alpine for s3cmd and `py3-magic`. The apk database tracks packages installed via apk, not the copied PostgreSQL tools. Pulling the base images requires `docker login dhi.io` with Docker Hub credentials.
- **Image scanning with DHI VEX**: CI scans the image with Trivy on pull requests (a local amd64 build) and after every publish, and uploads the results to GitHub code scanning. It first exports the OpenVEX statements that DHI publishes for the exact `dhi.io/alpine-base` digest the build used (`.github/scripts/dhi-vex.sh`, via Docker Scout), so findings DHI has triaged as `not_affected` are suppressed; the job summary lists them. `alpine-base` currently publishes no VEX, in which case the scan runs without it.
- **Read-only filesystem**: Container runs with read-only root filesystem
- **Non-root user**: Runs as the built-in `nonroot` user (uid 65532) instead of root. The s3cmd config is located via `S3CMD_CONFIG`, so the image also works when run as another uid (e.g. `runAsUser` in Kubernetes)
- **No new privileges**: Security option prevents privilege escalation
- **Temporary filesystem**: Uses tmpfs for temporary storage with size limits
- **Secret file support**: Credentials can be stored in Docker secrets

## 📁 Backup Naming Convention

By default, backups use fixed filenames (assuming S3 bucket versioning is enabled):
- Single database: `database_name_postgredump.sql.gz`
- All databases: `all_postgredump.sql.gz`

When `BACKUP_S3_NO_VERSIONING=true`, backups include timestamps to prevent overwrites:
- Single database: `YYYYMMDDHHMMSS_database_name_postgredump.sql.gz`
- All databases: `YYYYMMDDHHMMSS_all_postgredump.sql.gz`

**Note**: When using fixed filenames with versioning, ensure your S3 bucket has versioning enabled. Each backup will create a new version of the same object key, allowing you to access historical backups via version IDs.

---

## 🚦 Exit Status

The container exits non-zero when the backup fails, so orchestrators
(Kubernetes Jobs, etc.) correctly report failed runs.

---

**Disclaimer**: This repository was developed with the assistance of an AI assistant. Please review all code and configurations before use in production environments.