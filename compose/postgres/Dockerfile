# REQ: REQ-04-075
# PostgreSQL 19 + Apache AGE + pgBackRest on the pinned
# postgres base. AGE has no stable PG19 release, so it is
# built from the pinned PG19 release-branch commit (ADR-0113).
# pgBackRest here serves archive-push from archive_command;
# scheduled backups run from the backup service image.
# Pinned postgres base digest, split to keep lines short; the
# test rebuilds and checks the full digest (ADR-0113).
ARG PG_DIGEST_A=4ea94de574c17f0372722806c949757050f
ARG PG_DIGEST_B=bb1cd7648410fe45d6bba275cc00e
FROM postgres:19@sha256:${PG_DIGEST_A}${PG_DIGEST_B}

# Pinned Apache AGE source (PG19/v1.8.0-rc0, ADR-0113).
ARG AGE_COMMIT=d03d1cb07aab5919bb6b6019863143d0e46db024
ARG AGE_REPO=https://github.com/apache/age.git

COPY archive-push.sh /usr/local/bin/archive-push
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        bison build-essential flex git libreadline-dev \
        pgbackrest=2.60.1-1.pgdg13+1 \
        postgresql-server-dev-19 zlib1g-dev; \
    git clone "$AGE_REPO" /tmp/age; \
    cd /tmp/age; \
    git checkout "$AGE_COMMIT"; \
    git status --porcelain=v1 | grep -q . \
        && exit 1 || true; \
    make PG_CONFIG=/usr/lib/postgresql/19/bin/pg_config install; \
    cd /; \
    rm -rf /tmp/age; \
    apt-get purge -y --auto-remove bison build-essential flex git \
        libreadline-dev postgresql-server-dev-19 zlib1g-dev; \
    rm -rf /var/lib/apt/lists/*
RUN chmod 755 /usr/local/bin/archive-push
