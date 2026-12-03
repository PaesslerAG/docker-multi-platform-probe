# PROBE_VERSION is the version of the probe package on packages.paessler.com.
ARG PROBE_VERSION=4.3.0-1

FROM docker.io/library/debian:13-slim AS base
ARG DEBIAN_FRONTEND=noninteractive
# Every UID can write to the three directories. This lets the container run
# with any --user.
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

FROM base AS package
ARG DEBIAN_FRONTEND=noninteractive
ARG PROBE_VERSION
# These two files are copies of
# https://packages.paessler.com/keys/paessler.asc and
# https://packages.paessler.com/docs/apt-sources/trixie.sources.
COPY --chmod=0644 apt/paessler.asc /usr/share/keyrings/paessler-archive-keyring.asc
COPY --chmod=0644 apt/trixie.sources /etc/apt/sources.list.d/paessler.sources
WORKDIR /tmp
# libcap2-bin provides setcap.
# The prtgmpprobe package expects systemd, so the build only extracts it. The
# final stage copies the parts that the probe needs in a container.
# Ping sensors open raw sockets, so setcap adds CAP_NET_RAW to the probe binary.
# The kernel refuses to start that binary in a container without NET_RAW. For
# that case, the build keeps a copy of the binary without CAP_NET_RAW, and the
# entrypoint starts the copy.
RUN apt-get update \
    && apt-get -y install --no-install-recommends libcap2-bin \
    && apt-get download "prtgmpprobe=${PROBE_VERSION}" \
    && dpkg-deb --extract prtgmpprobe_*.deb /package \
    && install --directory /package/opt/paessler/share/scripts \
    && cp /package/opt/paessler/mpprobe/prtgmpprobe \
        /package/opt/paessler/mpprobe/prtgmpprobe-without-net-raw \
    && setcap cap_net_raw+ep /package/opt/paessler/mpprobe/prtgmpprobe

FROM base

LABEL org.opencontainers.image.authors="info@paessler.com"
LABEL org.opencontainers.image.vendor="Paessler GmbH"
# The MIT license covers the files of this repository. The Paessler terms at
# https://www.paessler.com/company/terms cover the probe.
LABEL org.opencontainers.image.licenses="MIT"

COPY --from=package /package/opt/paessler /opt/paessler
COPY --chmod=0555 run-prtgmpprobe.sh /run-prtgmpprobe.sh

# The SNMP and Cisco sensors write to HOME.
ENV HOME=/var/cache/paessler/mpprobe

# The container runs as this user by default. To use another UID, pass the
# same --user to provision and to the probe.
USER 23563:23563

ENTRYPOINT [ "/run-prtgmpprobe.sh" ]
