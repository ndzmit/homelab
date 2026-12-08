# Operations

## Where things live

| Item | Path on LibreELEC |
|---|---|
| Stack files (`docker-compose.yml`, `.env`, helper script) | `/var/media/DISK01/docker` |
| App configs | `/storage/<app>/config` (SD card, `CONFIG_ROOT`) |
| Media disk 1 | `/var/media/DISK01` (`MEDIA_ROOT`) |
| Media disk 2 | `/var/media/DISK02`, Toshiba 3 TB, ext4, label `DISK02` (`MEDIA2_ROOT`) |

The USB disk is mounted `noexec`. Run scripts from it through `sh` or `python3`.

## Running the stack

LibreELEC's Docker add-on has no Compose. On the Pi a POSIX `sh` helper script creates the same
containers with `docker run`. It supports `up`, `down`, `restart`, `update`, `pull`, `status`,
`logs`, `config` (dry run with secrets masked) and `backup`. It knows that transmission must be
recreated after gluetun.

On a host with Compose:

```sh
cp .env.example .env               # fill in real values
docker compose up -d               # create and start everything
docker compose ps                  # state of all containers
docker compose pull && docker compose up -d   # update images (settings are kept)
docker compose logs -f radarr      # follow logs
docker compose up -d --force-recreate gluetun transmission   # after any gluetun change
```

## Paths inside containers

| Container path | Host path | Used by |
|---|---|---|
| `/data` | `/var/media/DISK01` (Movies, Cartoons, TV Shows, TV Shows Cartoons, Downloads) | Transmission, Radarr, Sonarr |
| `/data2` | `/var/media/DISK02` (Cartoons, TV Shows Cartoons) | Transmission, Radarr, Sonarr |

- Transmission downloads to `/data/Downloads/complete/<radarr|sonarr>`.
- Root folders on DISK02: Radarr `/data2/Cartoons`, Sonarr `/data2/TV Shows Cartoons`.
- All three apps use the same paths, so no Remote Path Mapping is needed.
- Hardlinks work only within one disk, never between DISK01 and DISK02.

## Radarr and Sonarr behaviour

- Indexers: RSS off, Automatic Search off, Interactive Search on (manual control).
- Completed Download Handling off and "Remove Completed" off. Radarr and Sonarr do not copy
  finished downloads.
- Transmission renames and moves a finished torrent into Movies or TV Shows (rename +
  set-location). One file is both in the library and seeding.
- Remove such torrents from Transmission only without deleting data.
- Prowlarr sync level for Radarr and Sonarr: "Add and Remove Only".
- Radarr and Sonarr do not rename files. Naming rules are in `MEDIA-NAMING.md` on the disk root.

## Cleanup of idle torrents

A Python script runs daily at 04:00 from root's crontab on LibreELEC
(`/storage/.cache/cron/crontabs/root`). It talks to the Transmission RPC on `127.0.0.1:9091`.

| Rule | Action |
|---|---|
| Finished (100%) and no upload/download for 30 days | Removed from Transmission. Data is kept. |
| Unfinished and idle for 30 days | Written to the log only. Decide by hand. |

- Log: `/storage/transmission/cleanup.log` (last 2000 lines).
- Credentials come from `.env`. Supports `--dry-run` and `--days N`.

## Disks mounted after Docker at boot

The USB disks often appear about 80 s after boot, after Docker has started the containers. Those
containers then see empty `/data` and `/data2`.

`/storage/.config/autostart.sh` starts `/storage/.config/wait-disks.sh` in the background. It waits
for both disks and Docker, then restarts every container whose `/var/media/DISK0*` bind mount
looks empty. Log: `/storage/wait-disks.log`.

## Backup and restore

The helper script archives each `/storage/<app>` directory into `backup/<app>_<date>.tar.gz`
(excluding logs, `MediaCover`, `Backups`, pid files) and keeps the last 25 archives.

Restore one app:

```sh
docker compose stop radarr
tar -xzf backup/radarr_<date>.tar.gz -C /storage
docker compose start radarr
```

## Known TODO

- The old notes said Radarr and Sonarr run on the default `bridge` network, so Homepage reaches
  them by host IP. `docker-compose.yml` puts them on `arr-net`. Confirm on the box and align.
