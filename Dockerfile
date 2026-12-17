# === Runtime base =============================================================
# Hardened minimal base: busybox only, no package manager, runs as the
# built-in nonroot user (uid 65532). Named here so the build stage can seed
# its apk database from it.
FROM dhi.io/alpine-base:3.24 AS runtime

# DHI's Alpine 3.24 repository only ships PostgreSQL 18. Keep the client
# binaries and libpq together, built for the same Alpine release as runtime.
FROM postgres:19.0-alpine3.24 AS postgres

# === Build stage: stage the runtime packages into /rootfs =====================
FROM dhi.io/alpine-base:3.24-dev AS packages

# - The apk database is seeded from the runtime image, so packages it already
#   ships (DHI's hardened musl, openssl, busybox, CA bundle) are kept and only
#   missing packages are staged.
# - The DHI hardened repo is the default source (client libraries, tzdata,
#   ca-certificates-bundle); stock Alpine is only reachable via the @stock
#   tag, for s3cmd, which DHI does not carry. The Alpine branch is derived
#   from the image's own DHI repo URL so it matches after Renovate bumps.
# - --no-scripts skips install triggers (they would need a shell inside /rootfs).
# - The build fails if a runtime package would be replaced.
# The resulting apk database is kept so scanners (Trivy) see every package.
COPY --from=runtime /lib/apk/db/installed /rootfs/lib/apk/db/installed
RUN set -eu; R=/rootfs; db="$R/lib/apk/db/installed"; \
    pkgs() { awk -F: '/^P:/{p=$2} /^V:/{print p"="$2}' "$db" | sort; }; \
    pkgs > /tmp/runtime.pkgs; \
    mkdir -p "$R/etc/apk"; \
    cp -r /etc/apk/keys "$R/etc/apk/"; \
    sed -n 's/^P://p' "$db" > "$R/etc/apk/world"; \
    dhi="$(grep -m1 '://dhi.io/' /etc/apk/repositories)"; \
    v="$(echo "$dhi" | sed -n 's#.*/alpine/\(v[0-9.]*\)/main$#\1#p')"; \
    test -n "$v"; \
    printf '%s\n@stock https://dl-cdn.alpinelinux.org/alpine/%s/main\n@stock https://dl-cdn.alpinelinux.org/alpine/%s/community\n' \
      "$dhi" "$v" "$v" > "$R/etc/apk/repositories"; \
    apk add --root "$R" --no-cache --no-scripts \
      krb5-libs libedit libldap lz4-libs zlib zstd-libs \
      tzdata ca-certificates-bundle s3cmd@stock; \
    pkgs > /tmp/final.pkgs; \
    test -z "$(comm -23 /tmp/runtime.pkgs /tmp/final.pkgs)"; \
    find "$R/lib/apk" -mindepth 1 ! -path "$R/lib/apk/db" ! -path "$db" -exec rm -rf {} +; \
    rm -rf "$R/etc/apk" "$R/var/cache" "$R/etc/passwd" "$R/etc/group" "$R/etc/shadow"

# === Runtime stage ============================================================
FROM runtime

COPY --from=packages /rootfs /
COPY --from=postgres /usr/local/lib/libpq.so.5 /usr/lib/
COPY --from=postgres \
    /usr/local/bin/clusterdb /usr/local/bin/createdb /usr/local/bin/createuser \
    /usr/local/bin/dropdb /usr/local/bin/dropuser /usr/local/bin/pg_amcheck \
    /usr/local/bin/pg_basebackup /usr/local/bin/pg_dump /usr/local/bin/pg_dumpall \
    /usr/local/bin/pg_isready /usr/local/bin/pg_receivewal /usr/local/bin/pg_recvlogical \
    /usr/local/bin/pg_restore /usr/local/bin/pg_verifybackup /usr/local/bin/pgbench \
    /usr/local/bin/psql /usr/local/bin/reindexdb /usr/local/bin/vacuumdb /usr/bin/

COPY --chmod=755 backup /usr/local/bin/backup
COPY --chmod=755 entrypoint.sh /sbin/entrypoint.sh
# World-readable (it holds no credentials) and located via S3CMD_CONFIG, so
# s3cmd finds it whatever uid the container is run as.
COPY --chmod=644 s3cfg /etc/s3cmd/s3cfg
ENV S3CMD_CONFIG=/etc/s3cmd/s3cfg

USER 65532:65532

RUN pg_dump --version && pg_dumpall --version && pg_isready --version && psql --version

CMD ["/sbin/entrypoint.sh"]
