# REQ: REQ-04-074
# REQ: REQ-34-019
# Minimal custom OTel collector (Gap 249): built with the pinned
# ocb release from the manifest below, on distroless static.
# Pinned digests split to keep lines short (ARG halves are
# reassembled in FROM). All ARGs sit before the first FROM so
# they are global to every stage; stage-scoped ARGs would
# expand empty in later FROM lines. The test rebuilds and
# checks both full digests plus this ordering.
ARG BA=73f6aac48a16ea2b2858a8620b9dc9bfaabcbf5c4c4055d06cfe272
ARG BB=792ee9f02
ARG RA=afa5c872c891853ca7fcf1f12c3edb23f7eeef36
ARG RB=189728842dd51042ff57f7ab
# First stage (index 0): ocb builder.
FROM otel/opentelemetry-collector-builder:0.123.0@sha256:${BA}${BB}

# REQ: REQ-04-074
COPY builder-config.yaml /etc/builder-config.yaml
RUN /usr/local/bin/ocb --config=/etc/builder-config.yaml

FROM gcr.io/distroless/static-debian12:nonroot@sha256:${RA}${RB}

COPY --from=0 /build/otelcol-meanders /otelcol
ENTRYPOINT ["/otelcol"]
CMD ["--config=/etc/otelcol/otel-collector.yaml"]
