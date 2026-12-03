# Containerized Multi-Platform Probe for PRTG

This is the [Docker container][dockerhub] of the [Multi-Platform Probe] for Paessler PRTG.
Use this container to install and configure the multi-platform probe to monitor remote systems.

For more information about remote probes and PRTG, see the [PRTG Manual: Remote Probes and Multiple Probes][prtgmanual:probes].

  [dockerhub]: https://hub.docker.com/r/paessler/multi-platform-probe
  [Multi-Platform Probe]: https://www.paessler.com/manuals/prtg-multi-platform-probe
  [prtgmanual:probes]: https://www.paessler.com/manuals/prtg/remote_probes_and_multiple_probes
  [prtgmanual:scriptv2]: https://www.paessler.com/manuals/prtg/script_v2_sensor
  [TLS]: https://helpdesk.paessler.com/en/support/solutions/articles/76000045249-how-can-i-use-a-trusted-ssl-certificate-with-the-prtg-web-interface

## Compatibility and requirements

The multi-platform probe is usually backward compatible with at least three stable PRTG releases.
For more information on which multi-platform probe versions are compatible with
which PRTG versions, see the [Knowledge Base](https://helpdesk.paessler.com/en/support/solutions/articles/76000084909).

We recommend that you always update to the latest version of PRTG via the Auto-Update feature.

ℹ️ **Multi-platform probe 4.x** requires [**PRTG 26.4.126**](https://www.paessler.com/prtg/history/stable#26.4.126.1824) or later.

## How to use the multi-platform probe container

1. [Configure PRTG](#step-1-configure-prtg)
2. [Provision the probe](#step-2-provision-the-multi-platform-probe)
3. [Run the probe](#step-3-run-the-probe)

### Step 1: Configure PRTG

ℹ️ Before you begin:
* Make sure that PRTG is set up with a valid [TLS certificate][TLS] that lists the address of the PRTG core server in its Subject Alternative Names (SAN).
* Port 23563 of the PRTG core server must be reachable over UDP or TCP from where the container runs.

1. In **Setup** | **System Administration** | **Probes**, set **Probe Connection IP Addresses** to all addresses or to an address that the container can reach.
2. Restart the PRTG core server.

### Step 2: Provision the multi-platform probe

To run the multi-platform probe for PRTG, you have to provision it first.

#### Provision with the command line
The `provision` subcommand writes the configuration and the identity key of the probe into two volumes and prints the access token:

```sh
docker run --rm \
  -v prtg-probe-config:/etc/paessler/mpprobe \
  -v prtg-probe-identity:/var/lib/paessler/mpprobe \
  paessler/multi-platform-probe:latest \
  provision --address prtg.example.com
```

For more options, see [Customization](#customization).

#### Provision with the wizard
Instead of passing the settings to `provision`, you can use the interactive `wizard` subcommand.
The wizard guides you through all mandatory settings and writes the configuration and the identity key into the volumes.

##### Example: Run the wizard

The following example shows how to run the `wizard` interactively with [docker-compose.yml](docker-compose.yml).

```sh
docker compose run --rm admin wizard
```

or using `docker run`:

```sh
docker run -it --rm \
  -v prtg-probe-config:/etc/paessler/mpprobe \
  -v prtg-probe-identity:/var/lib/paessler/mpprobe \
  paessler/multi-platform-probe:latest \
  wizard
```

The container exits after the wizard finishes.

#### Add the access token in PRTG
Add the access token in PRTG under **Setup** | **System Administration** | **Probes** | **Multi-Platform Probes** | **Access Tokens**.

### Step 3: Run the probe

Start the probe:

```sh
docker run -d --name prtg-probe --restart unless-stopped \
  -v "$(pwd)/scripts:/opt/paessler/share/scripts:ro" \
  -v prtg-probe-config:/etc/paessler/mpprobe:ro \
  -v prtg-probe-identity:/var/lib/paessler/mpprobe:ro \
  --cap-add NET_RAW \
  paessler/multi-platform-probe:latest
```

Ping sensors need the `NET_RAW` capability. Without it, the probe starts and the Ping sensors show an error.

The probe writes the access token to its log on every start: `docker logs prtg-probe`.

With Docker Compose, start the probe from the directory that contains [docker-compose.yml](docker-compose.yml):

```sh
docker compose up -d
```

For Podman, find a Quadlet unit in [podman/prtg-probe.container](podman/prtg-probe.container).

## Customization

The `provision` subcommand takes the settings of the probe as options.
If you run `provision` again, it keeps the identity key and the settings that you do not pass.

| Option | Description |
| -- | -- |
| `--name <name>` | Set the name of the probe shown in PRTG. |
| `--ca-pem "$(cat ca.pem)"` | Trust a custom [CA certificate][TLS] in PEM format. |
| `--ca-thumbprint <SHA-256>` | Trust the CA that PRTG presents if the thumbprint matches. |
| `--server-name <name>` | Set the name in the certificate of PRTG if it differs from `--address`. |
| `--protocol tcp` | Establish the connection over TCP instead of QUIC. |
| `--force` | Replace the identity key. You need to enter the new access token in PRTG. |

For all available options, run `provision --help`.

To run the container as another user, pass the same `--user <UID>` to `provision` and to the probe.

To see all settings of the configuration file, run `docker run --rm paessler/multi-platform-probe:latest config-template`.
To keep the configuration in a Compose file instead of a volume, see [docker-compose.inline-config.yml](docker-compose.inline-config.yml).

Put the scripts for the [Script v2][prtgmanual:scriptv2] sensor into the `scripts` directory that you mount at `/opt/paessler/share/scripts`.

## Feedback and issues

We are thankful for any feedback or ideas on how to improve this container. If you want to submit feedback or report an issue, please open an issue in our [Issue Tracker].

 [Issue Tracker]: https://github.com/PaesslerAG/docker-multi-platform-probe/issues

## Licensing

See [LICENSE](./LICENSE) for the full MIT License text.
The probe in the container is subject to the [Paessler terms](https://www.paessler.com/company/terms).
