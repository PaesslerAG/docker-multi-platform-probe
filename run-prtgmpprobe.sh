#!/bin/bash
# This is the entrypoint of the container. It passes admin commands such as
# provision or wizard to probe-admin-tool. Everything else starts the probe.
set -eu

readonly PROBE_DIR=/opt/paessler/mpprobe
readonly CAP_NET_RAW_BIT=13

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

  # The probe binary carries the NET_RAW capability for the Ping sensors. The
  # kernel refuses to start it in a container that lacks NET_RAW. The copy
  # has no capability, so the probe still starts and only the Ping sensors
  # fail.
  # The CapBnd line of the status file lists the capabilities that the
  # container can use, as a hexadecimal bit mask.
  # When the checks fail we start the copy without NET_RAW.
  local process_status=''
  if [[ -r /proc/self/status ]]; then
    process_status="$(< /proc/self/status)"
  fi
  if [[ "${process_status}" =~ $'\nCapBnd:\t'([0-9a-f]+) ]] \
      && (( 16#${BASH_REMATCH[1]} >> CAP_NET_RAW_BIT & 1 )); then
    exec "${PROBE_DIR}/prtgmpprobe" "$@"
  fi
  exec "${PROBE_DIR}/prtgmpprobe-without-net-raw" "$@"
}

main "$@"
