ARG CONTROLLER=nginx/nginx-ingress:5.8.2
ARG BUILDER=debian:trixie-slim
ARG CRS=owasp/modsecurity-crs:4.30.0-nginx-202611190211@sha256:697812147e7eada5c668e9728c6439d4663476c69f68635d24fb7878aac0f26a
FROM ${CRS} AS crs
FROM ${CONTROLLER} AS controller-version
RUN nginx -v 2>&1 | sed -n 's/^nginx version: nginx\///p' > /tmp/nginx-version \
    && grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' /tmp/nginx-version
FROM ${BUILDER} AS build
# renovate: datasource=github-tags depName=owasp-modsecurity/ModSecurity-nginx
ARG CONNECTOR_VERSION=v1.0.4
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential ca-certificates curl libmodsecurity-dev libpcre2-dev zlib1g-dev
WORKDIR /src
COPY --from=controller-version /tmp/nginx-version /src/nginx-version
RUN NGINX_VERSION="$(cat /src/nginx-version)" \
    && curl -fsSLo nginx.tar.gz "https://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz" \
    && curl -fsSLo connector.tar.gz "https://codeload.github.com/owasp-modsecurity/ModSecurity-nginx/tar.gz/refs/tags/${CONNECTOR_VERSION}" \
    && tar -xzf nginx.tar.gz \
    && mkdir connector && tar -xzf connector.tar.gz -C connector --strip-components=1 \
    && cd "nginx-${NGINX_VERSION}" \
    && ./configure --with-compat --add-dynamic-module=/src/connector \
    && make -j"$(nproc)" modules \
    && install -m 644 objs/ngx_http_modsecurity_module.so /module.so \
    && dpkg-query -W | LC_ALL=C sort > /build-packages
FROM ${CONTROLLER}
USER root
RUN apt-get update && apt-get install -y --no-install-recommends libmodsecurity3t64 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=build /module.so /usr/lib/nginx/modules/ngx_http_modsecurity_module.so
COPY --from=crs /opt/owasp-crs/ /opt/owasp-crs/
COPY --from=crs /etc/modsecurity.d/unicode.mapping /etc/modsecurity.d/unicode.mapping
COPY --from=build /build-packages /usr/share/modsecurity-build/packages
