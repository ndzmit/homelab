# Transmission over VPN (Gluetun + ProtonVPN WireGuard)

Only Transmission uses the VPN. Radarr, Sonarr, Prowlarr, FlareSolverr and Kodi use the
normal home connection.

| Item                | Value                                                                  |
| ------------------- | ---------------------------------------------------------------------- |
| VPN client          | Gluetun `qmcgaw/gluetun:v3` (container `gluetun`)                      |
| Provider / protocol | ProtonVPN Plus, WireGuard (kernel module)                              |
| Servers             | P2P servers in Germany and Czech Republic (`PORT_FORWARD_ONLY=on`)     |
| Kill switch         | Gluetun firewall drops all traffic outside the tunnel                  |
| Incoming peers      | ProtonVPN NAT-PMP forwarded port, synced to the Transmission peer port |
| Web UI / RPC        | `http://192.168.88.13:9091` (published by gluetun)                     |
| Settings            | `.env`: `WIREGUARD_PRIVATE_KEY`, `VPN_SERVER_COUNTRIES`                |

## How it works

### Components and network

```mermaid
flowchart LR
    subgraph LAN["Home LAN 192.168.88.0/24"]
        Mac["Laptop / browser"]
        Router["MikroTik router<br/>home public IP"]
    end

    subgraph Host["LibreELEC 192.168.88.13 (Docker)"]
        subgraph NS["Shared network namespace of gluetun"]
            G["gluetun<br/>WireGuard client + firewall<br/>publishes :9091"]
            T["transmission<br/>network_mode: service:gluetun"]
            PS["port-sync<br/>(service inside transmission)"]
        end
        R["radarr :7878"]
        S["sonarr :8989"]
        P["prowlarr :9696"]
        PF[("CONFIG_ROOT/gluetun/pf/<br/>forwarded_port")]
        D[("/var/media/DISK01<br/>Downloads, Movies, TV Shows")]
    end

    VPN["ProtonVPN P2P server<br/>(DE / CZ)"]
    Peers["Torrent peers / trackers"]

    Mac -- "http :9091" --> G
    R -- "192.168.88.13:9091 (RPC)" --> G
    S -- "192.168.88.13:9091 (RPC)" --> G
    G -. "same network stack" .- T
    T -- "all traffic via wg0" --> G
    G == "WireGuard UDP 51820" ==> Router ==> VPN
    VPN <== "public VPN IP + forwarded port" ==> Peers
    G -- "writes" --> PF
    PS -- "reads" --> PF
    PS -- "transmission-remote -p PORT" --> T
    T -- "/data (whole disk)" --> D
    R -- "/data (rescan)" --> D
    S -- "/data (rescan)" --> D
    R & S & P -- "normal internet (no VPN)" --> Router
```

### Deployment

```mermaid
classDiagram
    direction LR
    class gluetun {
      image: qmcgaw/gluetun:v3
      network: arr-net
      cap: NET_ADMIN, /dev/net/tun
      ports: 9091:9091
      volume: CONFIG_ROOT/gluetun → /gluetun
      VPN_SERVICE_PROVIDER = protonvpn
      VPN_TYPE = wireguard
      SERVER_COUNTRIES = $VPN_SERVER_COUNTRIES
      PORT_FORWARD_ONLY = on
      VPN_PORT_FORWARDING = on
      status file: /gluetun/pf/forwarded_port
    }
    class transmission {
      image: linuxserver/transmission
      network: service:gluetun
      ports: none
      /config ← CONFIG_ROOT/transmission/config
      /data ← DISK01 (whole disk)
      /data2 ← DISK02 (whole disk)
      /custom-services.d ← port-sync
      /gluetun-pf (ro) ← CONFIG_ROOT/gluetun/pf
    }
    class port_sync {
      every 60 s
      read /gluetun-pf/forwarded_port
      compare with "Listen port"
      transmission-remote -p PORT -M
    }
    class radarr_sonarr {
      download client: 192.168.88.13:9091
      same /data paths, no remote path mapping
    }
    gluetun "1" o-- "1" transmission : shares network namespace
    transmission *-- port_sync : runs inside
    radarr_sonarr --> gluetun : RPC :9091
```

### Startup and port forwarding

```mermaid
sequenceDiagram
    autonumber
    actor U as Operator
    participant G as gluetun
    participant V as ProtonVPN server
    participant T as transmission
    participant S as port-sync

    U->>G: start gluetun
    G->>G: firewall: default DROP (kill switch)
    G->>V: WireGuard handshake (P2P server, DE/CZ)
    G->>G: healthcheck (DNS + TCP through tunnel)
    alt healthcheck fails
        G->>V: try next server (automatic)
    end
    G->>V: NAT-PMP: request port
    V-->>G: forwarded port (e.g. 52057)
    G->>G: allow input port on tun0, write /gluetun/pf/forwarded_port
    U->>T: recreate transmission in gluetun's network
    T->>T: daemon starts (RPC on :9091)
    loop every 60 s
        S->>S: read forwarded_port
        S->>T: transmission-remote -si (Listen port)
        opt ports differ
            S->>T: transmission-remote -p PORT -M
        end
    end
    Note over G,V: Gluetun renews the NAT-PMP lease about every 45 s.<br/>On reconnect the port can change; port-sync follows within 60 s.
```

### Kill switch

```mermaid
flowchart TD
    A["Packet from transmission"] --> B{"Leaves via wg0<br/>(VPN tunnel)?"}
    B -- yes --> C["ACCEPT → ProtonVPN → internet"]
    B -- no --> D{"Reply to LAN request<br/>(conntrack ESTABLISHED)?"}
    D -- yes --> E["ACCEPT (web UI / Radarr / Sonarr)"]
    D -- no --> F["DROP: home IP never leaks"]
```

If the VPN is down, gluetun keeps the firewall closed and reconnects on its own.
Transmission has no internet access until the tunnel is back.

## Rules

- Port 9091 is published by gluetun, not by transmission. Radarr and Sonarr use
  `192.168.88.13:9091` as the download client.
- Port 51413 is not published on the host. UPnP in Transmission is off.
- After gluetun is recreated or restarted, recreate transmission too. A plain
  `docker restart gluetun` leaves transmission attached to a dead network namespace.
  On LibreELEC the helper script does this automatically.

## Commands

Run on the box (`ssh root@192.168.88.13`).

### Run and stop (Compose host)

```sh
docker compose up -d gluetun transmission                     # start VPN, then transmission
docker compose up -d --force-recreate gluetun transmission    # reconnect VPN
docker compose restart transmission                           # restart only transmission
docker compose pull gluetun && docker compose up -d --force-recreate gluetun transmission
docker compose logs -f gluetun
```

### Check that it works

```sh
# Home IP vs Transmission IP (must differ), forwarded port, health
echo "home: $(curl -s https://ipinfo.io/ip)"
echo "vpn:  $(docker exec transmission wget -qO- https://ipinfo.io/ip)"
echo "port: $(cat /storage/gluetun/pf/forwarded_port)"
docker ps --format '{{.Names}}: {{.Status}}' | grep -E 'gluetun|transmission'

# Transmission uses the same port and it is open from the internet
docker exec transmission sh -c 'transmission-remote 127.0.0.1:9091 -n "$USER:$PASS" -si' | grep -E 'Listen port|Port forwarding'
docker exec transmission sh -c 'transmission-remote 127.0.0.1:9091 -n "$USER:$PASS" -pt'

# What gluetun and port-sync did
docker logs gluetun 2>&1 | grep -E 'Public IP|port forwarded|restarting VPN' | tail
docker logs transmission 2>&1 | grep 'port-sync\]'
```

Kill switch test (drops the VPN for a moment; gluetun recovers on its own):

```sh
docker exec gluetun ip link set wg0 down; sleep 3
docker exec transmission wget -T 5 -qO- https://ipinfo.io/ip || echo "no internet - kill switch OK"
```

In the browser: Transmission, Preferences, Network, **Test port** must report the port as open.
The Torrent Address detection magnet from <https://ipleak.net> must show a VPN IP.

### Change settings

```sh
# Countries (comma separated, quotes required when a name has a space)
sed -i 's|^VPN_SERVER_COUNTRIES=.*|VPN_SERVER_COUNTRIES="Germany,Czech Republic"|' .env

# New ProtonVPN key (account.proton.me, VPN, Downloads, WireGuard, NAT-PMP on)
sed -i 's|^WIREGUARD_PRIVATE_KEY=.*|WIREGUARD_PRIVATE_KEY=<new key>|' .env

# Apply
docker compose up -d --force-recreate gluetun transmission
```

## Troubleshooting

| Symptom                                                              | Cause and fix                                                                                                                                                               |
| -------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `restarting VPN because it failed to pass the healthcheck` in a loop | Server unreachable, or a new key is not yet on all servers (takes a few minutes). Gluetun tries other servers. If it never connects, check the key and countries in `.env`. |
| Web UI on :9091 does not open                                        | Check `docker ps`. If gluetun is up but transmission is not, recreate both.                                                                                                 |
| Port test reports closed                                             | Compare `forwarded_port` with `Listen port`; check `docker logs transmission \| grep port-sync`; make sure the Proton config was created with NAT-PMP on.                   |
| Downloads stalled after reboot                                       | Transmission is not running or is attached to an old namespace. Recreate gluetun and transmission.                                                                          |
| `.env: Republic: not found`                                          | A country with a space must be quoted: `VPN_SERVER_COUNTRIES="Germany,Czech Republic"`.                                                                                     |

### Rollback (Transmission without VPN)

In `docker-compose.yml`, remove `network_mode` and `depends_on` from transmission, add
`networks: [arr-net]` and ports `9091:9091`, `51413:51413`, `51413:51413/udp`, move `9091`
out of gluetun, then:

```sh
docker compose rm -sf gluetun transmission
docker compose up -d transmission
```
