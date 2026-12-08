# Dashboard and local domain names

## Domain names

Every service has a name `http://<app>.home`. Caddy routes by host name on port 80.

| Name | Target |
|---|---|
| `http://homepage.home` | `localhost:3000` |
| `http://radarr.home` | `localhost:7878` |
| `http://sonarr.home` | `localhost:8989` |
| `http://prowlarr.home` | `localhost:9696` |
| `http://transmission.home` | `localhost:9091` (published by gluetun) |
| `http://kodi.home` | `localhost:8080` (Kodi web server) |

- DNS: static entries on the MikroTik (`/ip dns static print where comment="media box"`), all
  pointing to `192.168.88.13`. `router.home` points to `192.168.88.1`. Clients get the router as
  DNS server via DHCP.
- The `IP:port` addresses still work; the ports stay published.
- In a browser, type the name with `http://` on the first visit, otherwise it may run a search.

## Caddy

| Item | Value |
|---|---|
| Image | `caddy:2`, container `caddy` |
| Network | `network_mode: host`, so it reaches every published port, including Kodi on 8080 |
| Config | `CONFIG_ROOT/caddy/Caddyfile` (after editing: `docker restart caddy`) |
| TLS | None. Plain HTTP, LAN only. |

- Admin API listens on `localhost:2019` only. Never expose it.
- Port `:2020` passes only `GET /reverse_proxy/upstreams` to the admin API, only from
  `127.0.0.1` and `172.16.0.0/12` (Docker); other sources get 403. The Homepage Caddy tile uses it.
- New app: add a block to the Caddyfile and a DNS name on the router.

## Homepage

`http://192.168.88.13:3000`, [gethomepage.dev](https://gethomepage.dev).

| File in `CONFIG_ROOT/homepage/config/` | Content |
|---|---|
| `services.yaml` | Service tiles |
| `widgets.yaml` | Top bar: CPU, RAM, temperature, free space on DISK01, DISK02, SD card, weather (Open-Meteo) |
| `settings.yaml` | Layout: `cardBlur: md`, `headerStyle: boxedWidgets`, group titles hidden, plain dark background |
| `bookmarks.yaml` | Bookmarks |
| `docker.yaml` | Container status through the read-only Docker socket |

- YAML changes apply on page reload; no restart needed.
- Homepage answers only to hosts in `HOMEPAGE_ALLOWED_HOSTS` (`192.168.88.13:3000,homepage.home`).
- `CONFIG_ROOT/homepage/images` is mounted read-only as `/app/public/images` for an optional
  background image (`background: {image: /images/<file>, opacity: 60}` in `settings.yaml`).
- Tile links (`href`) use the `.home` names; widgets use IPs or container names.

### Secrets

API keys and passwords are `HOMEPAGE_VAR_*` variables in `.env`, used in YAML as
`{{HOMEPAGE_VAR_...}}`. Only these variables are passed to the container, never the whole `.env`
(it contains the VPN key). After changing `.env`, recreate the container:
`docker compose up -d --force-recreate homepage`.

### Integrations configured outside Homepage

| Service | Setup |
|---|---|
| Gluetun | Control server auth in `CONFIG_ROOT/gluetun/auth/config.toml`, role `homepage` (key `HOMEPAGE_VAR_GLUETUN_KEY`), allows only `GET /v1/publicip/ip` and `GET /v1/portforward`. Port 8000 is not published on the host. |
| Kodi | Web server on port 8080, user `kodi`, password `HOMEPAGE_VAR_KODI_PASS`. Homepage has no Kodi widget; the tile is a `customapi` call to `XBMC.GetInfoLabels`. |
| MikroTik | Read-only user (group `homepage-ro`: read, api, rest-api). REST API at `http://192.168.88.1/rest`; the `www` service is limited to `192.168.88.0/24`. Tiles: router stats, running interfaces, Wi-Fi clients (`/interface/wifi/registration-table`). |
