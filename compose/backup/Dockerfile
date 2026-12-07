# REQ: REQ-04-075
# REQ: REQ-04-077
# Backup shipper: pgBackRest plus the SSH client for remote
# mode, on the same pinned postgres base as the database so
# client and server versions always agree (ADR-0113).
# Same pinned postgres base as the database so client and
# server versions always agree (split pin, see postgres).
ARG PG_DIGEST_A=4ea94de574c17f0372722806c949757050f
ARG PG_DIGEST_B=bb1cd7648410fe45d6bba275cc00e
FROM postgres:19@sha256:${PG_DIGEST_A}${PG_DIGEST_B}

RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        openssh-client pgbackrest=2.60.1-1.pgdg13+1; \
    rm -rf /var/lib/apt/lists/*

COPY entrypoint.sh /usr/local/bin/backup-entrypoint.sh
RUN chmod 755 /usr/local/bin/backup-entrypoint.sh
ENTRYPOINT ["/usr/local/bin/backup-entrypoint.sh"]
