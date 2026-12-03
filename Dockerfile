# Zapar web development image.
# Web-only on purpose: the product ships as an Android app. The Flutter SDK is downloaded for the
# build platform resolved from TARGETARCH (amd64 or arm64); an unsupported or unpublished
# platform fails the build instead of downloading or running anything.
FROM ubuntu:24.04

ARG FLUTTER_VERSION=3.41.6
ARG TARGETARCH

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        git \
        libglu1-mesa \
        nodejs \
        unzip \
        xz-utils \
    && rm -rf /var/lib/apt/lists/*

RUN set -eu; \
    case "${TARGETARCH:-}" in \
        amd64) asset="flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" ;; \
        arm64) asset="flutter_linux_arm64_${FLUTTER_VERSION}-stable.tar.xz" ;; \
        *) echo "no Flutter SDK published for linux/${TARGETARCH:-unknown} (unsupported TARGETARCH)" >&2; exit 1 ;; \
    esac; \
    url="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/${asset}"; \
    if ! curl -fsSIL --retry 3 --retry-delay 2 "$url" >/dev/null; then \
        echo "no Flutter SDK published for linux/${TARGETARCH:-unknown} at ${url}" >&2; \
        exit 1; \
    fi; \
    curl -fsSL --retry 3 --retry-delay 2 -o /tmp/flutter.tar.xz "$url"; \
    tar -xJf /tmp/flutter.tar.xz -C /opt; \
    rm /tmp/flutter.tar.xz; \
    git config --global --add safe.directory /opt/flutter

ENV PATH="/opt/flutter/bin:${PATH}" \
    PUB_CACHE=/var/pub-cache

RUN flutter config --no-analytics --enable-web \
    && flutter precache --web \
    && mkdir -p "${PUB_CACHE}"

WORKDIR /app

EXPOSE 8080

CMD ["flutter", "run", "-d", "web-server", "--web-hostname", "0.0.0.0", "--web-port", "8080"]
