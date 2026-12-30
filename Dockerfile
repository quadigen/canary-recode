ARG BASE_IMAGE=ubuntu:24.04
ARG SOURCE=release

FROM ${BASE_IMAGE} AS release
ARG TARGETARCH
ARG KINEMIUM_VERSION=latest
ARG KINEMIUM_REPOSITORY=quadigen/canary-recode
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl unzip \
    && rm -rf /var/lib/apt/lists/*
RUN set -eu; \
    case "${TARGETARCH:-$(dpkg --print-architecture)}" in \
        amd64) arch=x86_64 ;; \
        arm64) arch=arm64 ;; \
        *) echo "Kinemium has no Linux build for ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    base="https://github.com/${KINEMIUM_REPOSITORY}/releases"; \
    if [ "$KINEMIUM_VERSION" = latest ]; then \
        url="$base/latest/download/kinemium-linux-$arch.zip"; \
    else \
        url="$base/download/v${KINEMIUM_VERSION#v}/kinemium-linux-$arch.zip"; \
    fi; \
    curl -fsSL --retry 3 -o /tmp/kinemium.zip "$url"; \
    unzip -q /tmp/kinemium.zip -d /files; \
    chmod 755 /files/kinemium

FROM scratch AS local
COPY --from=kinemium-build / /files/

FROM ${SOURCE} AS files

FROM ${BASE_IMAGE}
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        libcurl4t64 \
        libegl1 \
        libfontconfig1 \
        libfreetype6 \
        libgl1 \
        libwebkit2gtk-4.1-0 \
        libx11-6 \
        tini \
    && rm -rf /var/lib/apt/lists/* \
    && userdel --remove ubuntu 2>/dev/null || true; \
    useradd --uid 1000 --home-dir /data --no-create-home --shell /usr/sbin/nologin kinemium \
    && mkdir -p /data /game \
    && chown kinemium:kinemium /data
COPY --from=files /files/ /opt/kinemium/
COPY docker/entrypoint.sh /usr/local/bin/kinemium-entrypoint
RUN chmod 755 /usr/local/bin/kinemium-entrypoint /opt/kinemium/kinemium \
    && ln -s /opt/kinemium/kinemium /usr/local/bin/kinemium
ENV HOME=/data LD_LIBRARY_PATH=/opt/kinemium
USER kinemium
WORKDIR /data
VOLUME /data
EXPOSE 1234/udp 1234/tcp
STOPSIGNAL SIGTERM
ENTRYPOINT ["tini", "--", "kinemium-entrypoint"]
