# Architecture

Overview diagram: [diagrams/homelab-v1.drawio.svg](diagrams/homelab-v1.drawio.svg).
VPN details: [vpn.md](vpn.md).

## Network topology

```mermaid
flowchart TB
    Internet((Internet))
    ISP["ISP<br/>CGNAT, WAN 10.100.x.x"]
    Proton["ProtonVPN<br/>P2P servers DE / CZ"]
    BTH["MikroTik BTH relay"]
    Remote["Remote laptop<br/>BTH client 192.168.216.3"]

    subgraph Home["Home LAN 192.168.88.0/24"]
        Router["MikroTik hAP ax3<br/>192.168.88.1<br/>DHCP, DNS *.home, firewall<br/>Pi-hole container"]
        Clients["LAN clients<br/>laptops, phones"]
        subgraph Pi["Raspberry Pi, LibreELEC 192.168.88.13"]
            Kodi["Kodi :8080"]
            subgraph Docker["Docker"]
                Caddy["caddy :80<br/>host network"]
                subgraph ArrNet["arr-net"]
                    Gluetun["gluetun :9091"]
                    Prowlarr["prowlarr :9696"]
                    Flare["flaresolverr :8191"]
                    Radarr["radarr :7878"]
                    Sonarr["sonarr :8989"]
                    Homepage["homepage :3000"]
                end
                Transmission["transmission<br/>gluetun netns"]
            end
        end
        Disk1[("DISK01<br/>/data")]
        Disk2[("DISK02<br/>/data2")]
    end

    Internet --- ISP --- Router
    Router --- Clients
    Router --- Pi
    Pi --- Disk1
    Pi --- Disk2
    Transmission -. "shares network" .- Gluetun
    Gluetun == "WireGuard tunnel" ==> Proton
    Remote == "WireGuard" ==> BTH ==> Router
    Prowlarr --> Flare
```

## Request path for `http://<app>.home`

```mermaid
sequenceDiagram
    participant B as Browser (LAN or BTH)
    participant D as MikroTik DNS
    participant C as Caddy :80 (host network)
    participant S as Service (localhost:port)

    B->>D: radarr.home?
    D-->>B: 192.168.88.13 (static entry)
    B->>C: GET / Host: radarr.home
    C->>S: reverse_proxy localhost:7878
    S-->>C: response
    C-->>B: response
```

## Media pipeline

```mermaid
flowchart LR
    User["User<br/>Interactive Search"] --> Radarr & Sonarr
    Prowlarr["Prowlarr<br/>indexers"] -- "sync: add and remove only" --> Radarr & Sonarr
    Flare["FlareSolverr"] -. "Cloudflare challenges" .- Prowlarr
    Radarr -- "RPC :9091" --> Transmission
    Sonarr -- "RPC :9091" --> Transmission
    Transmission["Transmission<br/>via VPN"] --> Downloads
    Downloads --> Library[("Movies, TV Shows,<br/>Cartoons")]
    Library -- "keeps seeding" --> Transmission
    Library --> Kodi["Kodi"]
```

## Design decisions

| Decision                                 | Reason                                                                               |
| ---------------------------------------- | ------------------------------------------------------------------------------------ |
| Only Transmission uses the VPN           | Indexer and metadata traffic does not need it; fewer moving parts.                   |
| Kill switch in gluetun                   | If the tunnel drops, Transmission has no internet; the home IP never leaks.          |
| No ports open to the internet            | CGNAT prevents it anyway; remote access only through BTH with a restricted firewall. |
| Same container paths in all apps         | No Remote Path Mapping needed.                                                       |
| Transmission moves finished files itself | One file is both in the library and seeding; no copies.                              |
| Caddy on host network                    | Reaches every published port, including Kodi, which is not a container.              |
