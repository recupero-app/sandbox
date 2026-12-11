# Baïkal CalDAV server for the sandbox: the official Baïkal release zip on
# the official PHP image, with nginx in the same container. Built by
# compose.yaml; never published.
#
# Pins:
# - PHP base image by tag and digest. Dependabot (docker) keeps it current
#   within PHP 8.2, the oldest PHP that Baïkal 0.13 supports.
# - Baïkal by version and the sha256 of its release zip. Dependabot cannot
#   track GitHub release assets; .github/workflows/baikal-release.yml opens
#   an issue when sabre-io/Baikal publishes a newer release.
FROM docker.io/library/php:8.2.36-fpm-alpine3.25@sha256:7e2cb8e4ba3953ed366f4f39001ce23598690f34c563b23f86db30fb242279af

# Baïkal 0.13.0 bundles sabre/dav 4.7.1 and sabre/vobject 4.6.1.
ARG BAIKAL_VERSION=0.13.0
ARG BAIKAL_SHA256=81e74df123230e863f608d228fdd7b9a1a788f60b04d37e6973c302192e83f32

# nginx serves Baïkal, curl is for the Compose healthcheck. The PHP image
# already has every extension Baïkal needs with SQLite (pdo_sqlite, dom,
# mbstring, xml).
RUN apk add --no-cache nginx curl \
 && curl -fsSL -o /tmp/baikal.zip \
      "https://github.com/sabre-io/Baikal/releases/download/${BAIKAL_VERSION}/baikal-${BAIKAL_VERSION}.zip" \
 && echo "${BAIKAL_SHA256}  /tmp/baikal.zip" | sha256sum -c - \
 && unzip -q /tmp/baikal.zip -d /var/www \
 && rm /tmp/baikal.zip \
 && chown -R www-data:www-data /var/www/baikal \
 && ln -sf /dev/stdout /var/log/nginx/access.log \
 && ln -sf /dev/stderr /var/log/nginx/error.log \
 && mkdir -p /etc/nginx/baikal.d

COPY nginx/baikal.conf /etc/nginx/http.d/default.conf
COPY start.sh /usr/local/bin/baikal-start

VOLUME /var/www/baikal/config /var/www/baikal/Specific
EXPOSE 80
ENTRYPOINT ["sh", "/usr/local/bin/baikal-start"]
