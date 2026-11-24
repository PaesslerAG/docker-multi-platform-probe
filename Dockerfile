# PRTG Multi-Platform Probe.
#
# The build stages run on the build platform and prepare the files for the
# target platform. The runtime stage only copies them into the base image, so a
# build for another architecture runs no code of that architecture and needs no
# emulation.

# Where the probe package comes from: "apt" downloads PROBE_VERSION from
# packages.paessler.com, "local" takes packages/prtgmpprobe_*.deb.
ARG PACKAGE_SOURCE=apt
ARG PROBE_VERSION=4.3.0-1

# The runtime base image for the target platform.
FROM docker.io/library/debian:13-slim AS base

FROM --platform=$BUILDPLATFORM docker.io/library/debian:13-slim AS build
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get -y install --no-install-recommends --no-install-suggests ca-certificates libcap2-bin

# The Debian architecture of each target platform.
FROM build AS build-amd64
ENV DEB_ARCH=amd64
FROM build AS build-arm64
ENV DEB_ARCH=arm64
FROM build AS build-arm
ENV DEB_ARCH=armhf

# python3-minimal runs Script v2 sensor scripts. apt resolves it against the
# package database of the base image and downloads the missing packages for the
# target architecture.
FROM build-${TARGETARCH} AS rootfs
COPY --from=base /var/lib/dpkg/status /rootfs/var/lib/dpkg/status
RUN apt-get -o APT::Architecture="${DEB_ARCH}" update \
    && apt-get -o APT::Architecture="${DEB_ARCH}" -o Dir::State::status=/rootfs/var/lib/dpkg/status \
        -y install --download-only --no-install-recommends --no-install-suggests python3-minimal
# Unpack the packages without their maintainer scripts and add them to the
# package database, so that image scanners see them. The base image links /bin,
# /lib and /sbin to /usr, so no package may bring its own.
RUN set -e; \
    for deb in /var/cache/apt/archives/*.deb; do \
        dpkg-deb --extract "${deb}" /rootfs; \
        { echo; dpkg-deb --field "${deb}"; echo "Status: install ok installed"; } >> /rootfs/var/lib/dpkg/status; \
    done; \
    test ! -e /rootfs/bin && test ! -e /rootfs/lib && test ! -e /rootfs/sbin; \
    apt-get -o APT::Architecture="${DEB_ARCH}" -o Dir::State::status=/rootfs/var/lib/dpkg/status check

FROM rootfs AS package-apt
ARG PROBE_VERSION
ADD --chmod=0644 https://packages.paessler.com/keys/paessler.asc /usr/share/keyrings/paessler-archive-keyring.asc
ADD --chmod=0644 https://packages.paessler.com/docs/apt-sources/trixie.sources /etc/apt/sources.list.d/paessler.sources
# apt-get download verifies the package against the signed repository index.
WORKDIR /tmp
RUN apt-get -o APT::Architecture="${DEB_ARCH}" update \
    && apt-get -o APT::Architecture="${DEB_ARCH}" download "prtgmpprobe=${PROBE_VERSION}"

FROM rootfs AS package-local
COPY packages/prtgmpprobe_*.deb /tmp/

FROM package-${PACKAGE_SOURCE} AS package
# Unpack the probe package without its maintainer scripts, which set up a
# systemd host. The ICMP monitoring module opens raw sockets, which need
# CAP_NET_RAW.
RUN dpkg-deb --extract /tmp/prtgmpprobe_*_"${DEB_ARCH}".deb /package \
    && mkdir --parents /rootfs/opt /rootfs/usr/bin \
    && cp --archive /package/opt/paessler /rootfs/opt/ \
    && ln --symbolic /opt/paessler/mpprobe/prtgmpprobe /opt/paessler/mpprobe/probe-admin-tool /rootfs/usr/bin/ \
    && setcap cap_net_raw+ep /rootfs/opt/paessler/mpprobe/prtgmpprobe

# The probe user, the system trust store for the TLS connection to PRTG, and the
# directories of the configuration, the identity key and HOME. These are
# world-writable with the sticky bit, so that `provision` and the probe work for
# any UID. The SNMP and Cisco sensors need a writable HOME.
COPY --from=base /etc/passwd /etc/group /rootfs/etc/
RUN echo "paessler_mpprobe:x:23563:23563::/var/cache/paessler/mpprobe:/usr/sbin/nologin" >> /rootfs/etc/passwd \
    && echo "paessler_mpprobe:x:23563:" >> /rootfs/etc/group \
    && install -D --mode=0644 /etc/ssl/certs/ca-certificates.crt /rootfs/etc/ssl/certs/ca-certificates.crt \
    && install --directory --mode=1777 \
        /rootfs/etc/paessler/mpprobe \
        /rootfs/var/lib/paessler/mpprobe \
        /rootfs/var/cache/paessler/mpprobe \
    && install --directory /rootfs/opt/paessler/share/scripts

# The runtime image. It never switches users: the runtime may choose another
# UID (--user).
FROM base

LABEL org.opencontainers.image.authors="info@paessler.com"
LABEL org.opencontainers.image.vendor="Paessler GmbH"
LABEL org.opencontainers.image.licenses="MIT"

COPY --from=package /rootfs/ /
COPY --chmod=0555 run-prtgmpprobe.sh /run-prtgmpprobe.sh

ENV HOME=/var/cache/paessler/mpprobe

USER 23563:23563

ENTRYPOINT [ "/run-prtgmpprobe.sh" ]
