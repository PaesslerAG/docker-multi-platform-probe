# PRTG Multi-Platform Probe.

# Where the probe package comes from: "apt" downloads PROBE_VERSION from
# packages.paessler.com, "local" takes packages/prtgmpprobe_*.deb.
ARG PACKAGE_SOURCE=apt
ARG PROBE_VERSION=4.3.0-1

# python3 runs Script v2 sensor scripts; python3-minimal lacks modules such as
# shlex, urllib and xml. ca-certificates is the trust store for the TLS
# connection to PRTG. The directories of the configuration, the identity key
# and HOME are world-writable with the sticky bit, so that `provision` and the
# probe work for any UID. The SNMP and Cisco sensors need a writable HOME.
FROM docker.io/library/debian:13-slim AS base
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get -y install --no-install-recommends ca-certificates python3 \
    && rm --recursive --force /var/lib/apt/lists/* \
    && groupadd --gid 23563 paessler_mpprobe \
    && useradd --uid 23563 --gid 23563 --no-create-home --home-dir /var/cache/paessler/mpprobe \
        --shell /usr/sbin/nologin paessler_mpprobe \
    && install --directory --mode=1777 \
        /etc/paessler/mpprobe \
        /var/lib/paessler/mpprobe \
        /var/cache/paessler/mpprobe \
    && ln --symbolic /opt/paessler/mpprobe/prtgmpprobe /opt/paessler/mpprobe/probe-admin-tool /usr/bin/

# setcap for the package stage.
FROM base AS build
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get -y install --no-install-recommends libcap2-bin

FROM build AS package-apt
ARG PROBE_VERSION
# The archive key and the apt source of packages.paessler.com, from
# https://packages.paessler.com/keys/paessler.asc and
# https://packages.paessler.com/docs/apt-sources/trixie.sources.
COPY --chmod=0644 apt/paessler.asc /usr/share/keyrings/paessler-archive-keyring.asc
COPY --chmod=0644 apt/trixie.sources /etc/apt/sources.list.d/paessler.sources
# apt-get download verifies the package against the repository index, which
# the archive key signs.
WORKDIR /tmp
RUN apt-get update \
    && apt-get download "prtgmpprobe=${PROBE_VERSION}"

FROM build AS package-local
COPY packages/prtgmpprobe_*.deb /tmp/

# Unpack the probe package without its maintainer scripts, which set up a
# systemd host. The ICMP monitoring module opens raw sockets, which need
# CAP_NET_RAW.
FROM package-${PACKAGE_SOURCE} AS package
RUN deb_arch="$(dpkg --print-architecture)" \
    && dpkg-deb --extract /tmp/prtgmpprobe_*_"${deb_arch}".deb /package \
    && install --directory /package/opt/paessler/share/scripts \
    && setcap cap_net_raw+ep /package/opt/paessler/mpprobe/prtgmpprobe

# The runtime image. It never switches users: the runtime may choose another
# UID (--user).
FROM base

LABEL org.opencontainers.image.authors="info@paessler.com"
LABEL org.opencontainers.image.vendor="Paessler GmbH"
# The MIT license covers the files of this repository. The Paessler terms at
# https://www.paessler.com/company/terms cover the probe.
LABEL org.opencontainers.image.licenses="MIT"

COPY --from=package /package/opt/paessler /opt/paessler
COPY --chmod=0555 run-prtgmpprobe.sh /run-prtgmpprobe.sh

ENV HOME=/var/cache/paessler/mpprobe

USER 23563:23563

ENTRYPOINT [ "/run-prtgmpprobe.sh" ]
