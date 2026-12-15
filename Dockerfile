FROM debian:trixie-slim

# Versions are bumped by Renovate (renovate.json). mc comes from MinIO's AIStor channel (the community
# dl.min.io/client channel is no longer updated); it has no machine-readable release feed, so bump MC_VERSION by hand
# (latest: https://dl.min.io/aistor/mc/release/linux-amd64/mc.sha256sum).
# renovate: datasource=github-releases depName=rustic-rs/rustic
ARG RUSTIC_VERSION=v0.12.0
ARG MC_VERSION=RELEASE.2026-09-19T15-24-59Z

# Set by buildx for every platform (amd64, arm64)
ARG TARGETARCH

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    cron bash curl tzdata ca-certificates && \
    rm -rf /var/lib/apt/lists/*

# Download rustic and mc for the target platform and verify both against their published sha256 sums
RUN set -eux; \
    case "${TARGETARCH:-$(dpkg --print-architecture)}" in \
        amd64) RUSTIC_ARCH="x86_64-unknown-linux-musl";  MC_ARCH="linux-amd64" ;; \
        arm64) RUSTIC_ARCH="aarch64-unknown-linux-musl"; MC_ARCH="linux-arm64" ;; \
        *) echo "Unsupported architecture: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    cd /tmp; \
    RUSTIC_TGZ="rustic-${RUSTIC_VERSION}-${RUSTIC_ARCH}.tar.gz"; \
    curl -fsSLO "https://github.com/rustic-rs/rustic/releases/download/${RUSTIC_VERSION}/${RUSTIC_TGZ}"; \
    curl -fsSLO "https://github.com/rustic-rs/rustic/releases/download/${RUSTIC_VERSION}/${RUSTIC_TGZ}.sha256"; \
    sha256sum -c "${RUSTIC_TGZ}.sha256"; \
    tar -xzf "${RUSTIC_TGZ}" -C /usr/local/bin rustic; \
    MC_FILE="mc.${MC_VERSION}"; \
    curl -fsSLO "https://dl.min.io/aistor/mc/release/${MC_ARCH}/${MC_FILE}"; \
    curl -fsSLO "https://dl.min.io/aistor/mc/release/${MC_ARCH}/${MC_FILE}.sha256sum"; \
    sha256sum -c "${MC_FILE}.sha256sum"; \
    install -m 0755 "${MC_FILE}" /usr/local/bin/mc; \
    rm -f /tmp/rustic-* /tmp/mc.*; \
    chmod 0755 /usr/local/bin/rustic; \
    rustic --version; \
    mc --version | head -1

# Interactive sessions (`docker exec -it ... bash`) source the sanitized environment written by start.sh
RUN echo '\n# Source sanitized environment variables if available' >> /root/.bashrc && \
    echo 'if [ -f /etc/profile.d/00-rustic-env.sh ]; then . /etc/profile.d/00-rustic-env.sh; fi' >> /root/.bashrc

COPY --chmod=0755 backup.sh restore.sh prune.sh cache-cleanup.sh /usr/local/bin/
COPY --chmod=0755 start.sh /start.sh

LABEL org.opencontainers.image.source="https://github.com/Eretuk/docker-rustic-backup" \
      org.opencontainers.image.description="rustic backups to S3 on a cron schedule (backup / prune / restore roles)"

CMD ["/start.sh"]
