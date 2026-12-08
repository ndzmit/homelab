# Homelab

Home media server: Kodi for playback and a Docker "arr" stack for finding and downloading
media. Version 1 runs on a Raspberry Pi with LibreELEC.

![Homelab v1 overview](docs/diagrams/homelab-v1.drawio.svg)

## Hardware

| Device | Role | Address |
|---|---|---|
| MikroTik hAP ax3 (RouterOS 7) | Router, firewall, DHCP, DNS `*.home`, Back To Home VPN | `192.168.88.1` |
| Raspberry Pi, LibreELEC | Kodi, Docker host | `192.168.88.13` |
| DISK01 (USB) | Media and downloads, mounted as `/data` | `/var/media/DISK01` |
| DISK02 (USB, Toshiba 3 TB, ext4) | Cartoons, mounted as `/data2` | `/var/media/DISK02` |

## Services

| Service | Image | Port | URL | Purpose |
|---|---|---|---|---|
| Gluetun | `qmcgaw/gluetun:v3` | 9091 (for Transmission) | - | ProtonVPN WireGuard client with kill switch |
| Transmission | `lscr.io/linuxserver/transmission` | via gluetun | `http://transmission.home` | Torrent client, all traffic through the VPN |
| Prowlarr | `lscr.io/linuxserver/prowlarr` | 9696 | `http://prowlarr.home` | Indexer manager, syncs to Radarr and Sonarr |
| FlareSolverr | `ghcr.io/flaresolverr/flaresolverr` | 8191 (localhost) | - | Cloudflare challenge solver for Prowlarr |
| Radarr | `lscr.io/linuxserver/radarr` | 7878 | `http://radarr.home` | Movies |
| Sonarr | `lscr.io/linuxserver/sonarr` | 8989 | `http://sonarr.home` | TV shows |
| Homepage | `ghcr.io/gethomepage/homepage` | 3000 | `http://homepage.home` | Dashboard |
| Caddy | `caddy:2` | 80 (host network) | - | Reverse proxy for `http://<app>.home` |
| Kodi | LibreELEC (not a container) | 8080 | `http://kodi.home` | Media player |

## Design notes

- Only Transmission uses the VPN. It runs in gluetun's network namespace; if the tunnel is down,
  it has no internet access.
- No service is exposed to the internet. The ISP uses CGNAT. Remote access goes through MikroTik
  Back To Home, and a firewall rule limits the remote client to the media box.
- Transmission, Radarr and Sonarr use the same container paths (`/data`, `/data2`), so no Remote
  Path Mapping is needed.
- Transmission moves finished downloads into the library and keeps seeding from there. Idle
  torrents are removed after 30 days; the files stay.
- Secrets live in `.env`, which is not in the repository. See `.env.example`.

## Quick start

On a host with Docker Compose:

```sh
cp .env.example .env     # fill in real values
docker compose up -d
docker compose ps
```

LibreELEC's Docker add-on has no Compose. On the Raspberry Pi the same containers are created
with `docker run` by a helper script. See [docs/operations.md](docs/operations.md).

After gluetun is recreated or restarted, recreate transmission too:

```sh
docker compose up -d --force-recreate gluetun transmission
```

## Repository layout

| Path | Content |
|---|---|
| `docker-compose.yml` | Full stack definition |
| `.env.example` | All settings with placeholder values |
| `docs/architecture.md` | Network topology, request path, media pipeline (Mermaid) |
| `docs/vpn.md` | Gluetun, ProtonVPN, kill switch, port forwarding |
| `docs/remote-access.md` | MikroTik Back To Home and firewall rules |
| `docs/dashboard.md` | Homepage, Caddy, `*.home` DNS names |
| `docs/operations.md` | Paths, app behaviour, cleanup, boot, backup and restore |
| `docs/diagrams/` | Overview diagram: draw.io editable SVG (open the file in draw.io to edit) |

## Roadmap

| Version | Platform | Status |
|---|---|---|
| v1 | Raspberry Pi, LibreELEC, Docker | Done |
| v2 | Lenovo ThinkCentre M720q, Proxmox VE | Planned |

v2 moves the Docker stack to a Proxmox VM or LXC, with snapshots and backups. v1 stays
available under the `v1.0.0` tag.
