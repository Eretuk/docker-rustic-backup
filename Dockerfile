FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0

# Bumped by Renovate (renovate.json)
# renovate: datasource=github-releases depName=rustic-rs/rustic
ARG RUSTIC_VERSION=v0.12.0

# Set by buildx for every platform (amd64, arm64)
ARG TARGETARCH

ENV DEBIAN_FRONTEND=noninteractive

# upgrade: pick up Debian security fixes that are not in the base image yet (glibc etc.)
RUN apt-get update && apt-get upgrade -y && apt-get install -y --no-install-recommends \
    cron bash curl tzdata ca-certificates && \
    rm -rf /var/lib/apt/lists/*

# Download rustic for the target platform and verify it against the published sha256 sum
RUN set -eux; \
    case "${TARGETARCH:-$(dpkg --print-architecture)}" in \
        amd64) RUSTIC_ARCH="x86_64-unknown-linux-musl" ;; \
        arm64) RUSTIC_ARCH="aarch64-unknown-linux-musl" ;; \
        *) echo "Unsupported architecture: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    cd /tmp; \
    RUSTIC_TGZ="rustic-${RUSTIC_VERSION}-${RUSTIC_ARCH}.tar.gz"; \
    curl -fsSLO "https://github.com/rustic-rs/rustic/releases/download/${RUSTIC_VERSION}/${RUSTIC_TGZ}"; \
    curl -fsSLO "https://github.com/rustic-rs/rustic/releases/download/${RUSTIC_VERSION}/${RUSTIC_TGZ}.sha256"; \
    sha256sum -c "${RUSTIC_TGZ}.sha256"; \
    tar -xzf "${RUSTIC_TGZ}" -C /usr/local/bin rustic; \
    rm -f /tmp/rustic-*; \
    chmod 0755 /usr/local/bin/rustic; \
    rustic --version

# Interactive sessions (`docker exec -it ... bash`) source the sanitized environment written by start.sh
RUN echo '\n# Source sanitized environment variables if available' >> /root/.bashrc && \
    echo 'if [ -f /etc/profile.d/00-rustic-env.sh ]; then . /etc/profile.d/00-rustic-env.sh; fi' >> /root/.bashrc

COPY --chmod=0755 backup.sh restore.sh prune.sh cache-cleanup.sh /usr/local/bin/
COPY --chmod=0755 start.sh /start.sh

LABEL org.opencontainers.image.source="https://github.com/Eretuk/docker-rustic-backup" \
      org.opencontainers.image.description="rustic backups to S3 on a cron schedule (backup / prune / restore roles)"

CMD ["/start.sh"]
