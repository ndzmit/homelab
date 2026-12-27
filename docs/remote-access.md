# Remote access (MikroTik Back To Home)

The ISP uses CGNAT: WAN `ether1` has a private `10.100.x.x` address. Port forwarding from the
internet is not possible. Remote access uses MikroTik Back To Home (BTH): WireGuard through
MikroTik's relay, which works behind CGNAT.

No service is exposed to the internet. Transmission, Radarr, Sonarr and Prowlarr are reachable
only from the LAN or through BTH.

## Setup

| Item        | Value                                                                                                  |
| ----------- | ------------------------------------------------------------------------------------------------------ |
| Router      | MikroTik hAP ax3, RouterOS 7                                                                           |
| Feature     | `IP > Cloud > Back To Home`, interface `back-to-home-vpn`                                              |
| BTH network | `192.168.216.0/24`, router `192.168.216.1`                                                             |
| Endpoint    | `<id>.vpn.mynetname.net:<port>` (port is in the exported config and changes when BTH keys are revoked) |
| Client      | One BTH user with `allow-lan=yes`, address `192.168.216.3`                                             |

Peer `192.168.216.2` always exists while BTH is on. It is the built-in legacy config, recreated by
RouterOS. It cannot be deleted, only re-keyed.

## Split tunnel client config

Only home traffic goes through the VPN. Changes to the exported client config:

- `AllowedIPs = 192.168.88.0/24, 192.168.216.0/24` instead of `0.0.0.0/0, ::/0`.
- Remove the `DNS = 192.168.216.1` line, so the client keeps its own DNS.
- Keep the second `[Peer]` with `AllowedIPs = 0.0.0.0/32`. It is the MikroTik relay entry.

After connecting, open `http://192.168.88.13:3000` (Homepage) and other services by LAN IP.

## Firewall: BTH client reaches only the media box

`allow-lan=yes` alone gives full access to the LAN and the router. Firewall rules with comments
starting with `BTH media-only` limit every address in the list `bth-media-only`:

| Chain          | Allowed                                                                       | Everything else            |
| -------------- | ----------------------------------------------------------------------------- | -------------------------- |
| forward        | Only `192.168.88.13`, all ports (Homepage, arr apps, Transmission, Kodi, SSH) | Dropped                    |
| input (router) | Web page tcp/80 and ping                                                      | Dropped (Winbox, SSH, API) |

The rules match `connection-state=new` and sit before the defconf rules (before "accept
established" in input, before the fasttrack rule in forward). The BTH interface is in the `LAN`
list and would otherwise be accepted by "drop all not coming from LAN". If the BTH user is
recreated, check its address with `/interface wireguard peers print` and update the list.

## Router commands

Winbox, New Terminal, as admin:

```text
/ip cloud back-to-home-user print                                     # users
/ip cloud back-to-home-user add name="<name>" allow-lan=yes           # new device
/ip cloud back-to-home-user show-client-config [find name="<name>"]   # config + QR (contains the private key)
/ip cloud back-to-home-user remove [find name="<name>"]               # revoke one device
/interface wireguard peers print                                      # last handshake and traffic per device

/ip firewall address-list print where list=bth-media-only
/ip firewall filter print stats where comment~"BTH media-only"        # counters

# undo the restriction
/ip firewall filter remove [find comment~"BTH media-only"]
/ip firewall address-list remove [find list=bth-media-only]
```

`/ip cloud set back-to-home-vpn=revoked-and-disabled` revokes all keys and deletes all BTH users.

## Fallback

If a network blocks outgoing UDP, the tunnel does not connect. A fallback is Tailscale on the
media box (it can fall back to HTTPS/443). Not set up.
