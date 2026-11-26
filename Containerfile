# SPDX-FileCopyrightText: © 2026 Clifford Weinmann <https://www.cliffordweinmann.com/>
# SPDX-License-Identifier: MIT-0

# ARGs to be passed at build time:
#  ARG BUILD_TIME="RFC 3339 build time"
#  ARG GIT_REVISION="$(git rev-parse @)"

ARG BASEIMAGE="docker.io/library/alpine:3.24.4"
ARG NGINX_UID="101"
ARG NGINX_GID="101"

#----------------------------------------------------------------------#
#-# Base Nginx image
# Based on https://nginx.org/en/linux_packages.html
FROM ${BASEIMAGE} AS nginx

RUN apk add --no-cache openssl curl ca-certificates gettext-envsubst tzdata

RUN printf "%s%s%s\n" "@nginx https://nginx.org/packages/mainline/alpine/v" $(egrep -o '^[0-9]+\.[0-9]+' /etc/alpine-release) "/main" >> /etc/apk/repositories
RUN echo 'Import nginx signing key' \
	&& curl -o /tmp/nginx_signing.rsa.pub https://nginx.org/keys/nginx_signing.rsa.pub \
	&& echo 'e09fa32f0a0eab2b879ccbbc4d0e4fb9751486eedda75e35fac65802cc9faa266425edf83e261137a2f4d16281ce2c1a5f4502930fe75154723da014214f0655 /tmp/nginx_signing.rsa.pub' | sha512sum -c - \
	&& mv /tmp/nginx_signing.rsa.pub /etc/apk/keys/

ARG NGINX_UID
ARG NGINX_GID
RUN addgroup -g ${NGINX_GID} -S nginx \
	&& adduser -S -D -H -u ${NGINX_UID} -h /var/cache/nginx -s /sbin/nologin -G nginx -g nginx nginx

ARG NGINX_VERSION
RUN apk add --no-cache "nginx@nginx=~${NGINX_VERSION}"

# Fix CVE-2026-4738 in zlib=1.3.2-r1 (present in docker.io/library/alpine:3.24.4)
# Improper Restriction of Operations within the Bounds of a Memory Buffer
RUN apk add --no-cache zlib=1.4-r0

RUN ln -sf /dev/stdout /var/log/nginx/access.log \
	&& ln -sf /dev/stderr /var/log/nginx/error.log \
	&& umask 022 \
	&& mkdir /docker-entrypoint.d

# Files from https://github.com/nginx/docker-nginx
COPY --chmod=0755 build/templates/docker-entrypoint.sh /
COPY --chmod=0755 build/templates/10-listen-on-ipv6-by-default.sh /docker-entrypoint.d/
COPY --chmod=0755 build/templates/15-local-resolvers.envsh /docker-entrypoint.d/
COPY --chmod=0755 build/templates/20-envsubst-on-templates.sh /docker-entrypoint.d/
COPY --chmod=0755 build/templates/30-tune-worker-processes.sh /docker-entrypoint.d/

ENTRYPOINT ["/docker-entrypoint.sh"]
EXPOSE 8080/tcp
STOPSIGNAL SIGQUIT
CMD ["nginx", "-g", "daemon off;"]

LABEL maintainer="Clifford Weinmann <https://www.cliffordweinmann.com/>"
LABEL org.opencontainers.image.authors="Clifford Weinmann <https://www.cliffordweinmann.com/>"
LABEL org.opencontainers.image.description="Unprivileged NGINX"
LABEL org.opencontainers.image.licenses="MIT-0"
LABEL org.opencontainers.image.source="https://github.com/clifford2/nginx-unprivileged"
LABEL org.opencontainers.image.title="nginx-unprivileged"
LABEL org.opencontainers.image.url="https://github.com/clifford2/nginx-unprivileged"

# RUN /sbin/apk update && /sbin/apk upgrade && rm -rf /var/cache/apk/*

# Add Nginx config files
COPY --chmod=0644 build/templates/nginx.conf /etc/nginx/nginx.conf
COPY --chmod=0644 build/templates/nginx-default.conf /etc/nginx/conf.d/default.conf

# Directory belongs to root by default, but our entrypoint script needs to overwrite content
ARG NGINX_UID
ARG NGINX_GID
RUN chown -R ${NGINX_UID}:${NGINX_GID} /usr/share/nginx/html

# Necessary in case we're running the container with a read-only root filesystem
VOLUME ["/usr/share/nginx/html"]

ARG APP_VERSION
LABEL org.opencontainers.image.version="${APP_VERSION}"
ARG GIT_REVISION
LABEL org.opencontainers.image.revision="${GIT_REVISION}"

# Security updates: `apk upgrade` brings all packages up to the latest versions
# in this Alpine release, and tools not needed at runtime (curl, apk-tools, xz,
# tar) are removed to reduce the attack surface.
# BUILD_DATE should break old caches of the update & upgrade layers
ARG BUILD_DATE
RUN echo "Upgrading OS on ${BUILD_DATE}" \
    && apk upgrade --no-cache \
    && apk del apk-tools \
    && rm -rf /tmp/* /usr/share/man /etc/logrotate.d /usr/src /var/cache/apk /etc/apk

USER $NGINX_UID

ARG BUILD_TIME
LABEL org.opencontainers.image.created="${BUILD_TIME}"
