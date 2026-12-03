# Zapar web development image.
# Web-only on purpose: the product ships as an Android app. The base image is x64 so it
# runs on developer machines and CI runners; Flutter itself is not platform-specific here.
FROM ubuntu:24.04

ARG FLUTTER_VERSION=3.41.6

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

RUN curl -fsSL \
        "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
        -o /tmp/flutter.tar.xz \
    && tar -xJf /tmp/flutter.tar.xz -C /opt \
    && rm /tmp/flutter.tar.xz \
    && git config --global --add safe.directory /opt/flutter

ENV PATH="/opt/flutter/bin:${PATH}" \
    PUB_CACHE=/var/pub-cache

RUN flutter config --no-analytics --enable-web \
    && flutter precache --web \
    && mkdir -p "${PUB_CACHE}"

WORKDIR /app

EXPOSE 8080

CMD ["flutter", "run", "-d", "web-server", "--web-hostname", "0.0.0.0", "--web-port", "8080"]
