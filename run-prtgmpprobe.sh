#!/bin/bash
# Entrypoint for the PRTG Multi-Platform Probe container.
#
# probe-admin-tool commands run the admin tool; anything else starts the probe.
# Both use the well-known locations of the configuration and the identity key.
set -eu

readonly PROBE_DIR=/opt/paessler/mpprobe

main() {
  case "${1-}" in
    wizard | provision | identity | config-template | check | help)
      exec "${PROBE_DIR}/probe-admin-tool" "$@"
      ;;
    probe-admin-tool)
      shift
      exec "${PROBE_DIR}/probe-admin-tool" "$@"
      ;;
  esac

  # The probe binary carries the file capability CAP_NET_RAW (bit 13) for the
  # raw ICMP sockets of the ping sensors. Without it in the bounding set, the
  # kernel refuses to execute the binary. With no_new_privs, the binary runs
  # without it.
  local status bounding_set
  status="$(< /proc/self/status)"
  bounding_set="${status#*$'\nCapBnd:\t'}"
  if (( (16#${bounding_set%%$'\n'*} >> 13 & 1) == 0 )); then
    echo >&2 "Error: the probe needs the NET_RAW capability. Add it: --cap-add NET_RAW (podman does not grant it by default)."
    exit 126
  fi
  if [[ "${status}" == *$'\nNoNewPrivs:\t1\n'* ]]; then
    echo >&2 "Warning: the container runs with no_new_privs (--security-opt no-new-privileges), so the probe does not get NET_RAW and ping sensors will fail."
  fi
  exec "${PROBE_DIR}/prtgmpprobe" "$@"
}

main "$@"
