# theshed-zomboid

A Docker container for a Project Zomboid dedicated server. Configure everything via a single `.env` file — server settings, sandbox variables, and mods pulled directly from a Steam Workshop collection.

## Features

- **Single `.env` config** — server properties and sandbox vars are all env vars
- **Steam collection support** — point at a collection URL and mods are fetched, downloaded, and wired up automatically
- **Beta branch support** — pin to any Steam beta branch (e.g. `iwbums`)
- **Automatic updates** — server and mods update on each container restart (configurable)
- **Mod update watcher** — polls Steam for mod updates and restarts the server automatically when a new version is detected
- **Scheduled restarts** — restart daily at a set time or on an interval, with in-game countdown warnings
- **Separated volumes** — server binaries and game data (saves, config, logs) in separate bind mounts

## Quick Start

```bash
git clone https://github.com/fillier/theshed-zomboid.git
cd theshed-zomboid
cp .env.example .env
```

Edit `.env` to set your server name, admin password, and any mods you want, then:

```bash
docker compose up -d
docker compose logs -f
```

The server binaries (~3GB) will download on the first run via SteamCMD.

## Configuration

All configuration lives in `.env`. See [`.env.example`](.env.example) for the full reference with comments.

### Core Settings

| Variable | Default | Description |
|---|---|---|
| `SERVER_NAME` | `zomboid` | Server name (used for config filenames) |
| `ADMIN_PASSWORD` | `changeme` | Server admin password |
| `SERVER_PORT` | `16261` | Primary UDP game port |
| `RCON_PORT` | `27015` | RCON TCP port |
| `UPDATE_ON_START` | `true` | Re-run SteamCMD to update the server binary on each restart |
| `UPDATE_MODS` | `true` | Mod download behaviour on start (see [Updating](#updating)) |
| `BETA_BRANCH` | *(empty)* | Target a Steam beta branch (e.g. `iwbums`) |
| `TZ` | `UTC` | Timezone for scheduled restarts (e.g. `Australia/Sydney`) |

### Mods — Steam Collection

Set `STEAM_COLLECTION_ID` to the numeric ID from your Steam Workshop collection URL:

```
https://steamcommunity.com/sharedfiles/filedetails/?id=2982072751
                                                       ^^^^^^^^^^
```

```env
STEAM_COLLECTION_ID=2982072751
```

On startup the container will:
1. Fetch all workshop item IDs from the collection via the Steam API
2. Download each item via SteamCMD
3. Parse the `mod.info` files to get the PZ mod IDs
4. Auto-populate `Mods=` and `WorkshopItems=` in the server config

To include individual mods not in the collection, add them as a comma-separated list:

```env
EXTRA_WORKSHOP_IDS=2392847436,2100026811
```

### Scheduled Restarts

The server can restart automatically on a schedule, with in-game countdown warnings sent via RCON.

```env
TZ=Australia/Sydney             # timezone for the HH:MM schedule
RCON_PASSWORD=yourpassword      # enables in-game warnings; also sets RCONPassword= in server config
RESTART_SCHEDULE=04:00          # restart daily at 4 AM local time
RESTART_WARN_MINUTES=10         # warn players 10, 5, and 1 minute before restart
```

`RESTART_SCHEDULE` formats:

| Format | Example | Behaviour |
|---|---|---|
| `HH:MM` | `04:00` | Restart daily at that local time (respects `TZ`) |
| `Xh` | `6h` | Restart every X hours from container start |
| `Xm` | `30m` | Restart every X minutes (useful for testing) |
| *(empty)* | | No scheduled restart |

Leave `RCON_PASSWORD` blank to restart silently without in-game warnings.

### Mod Update Watcher

The mod update watcher polls Steam in the background and automatically restarts the server when a newer version of any workshop item is detected. When an update is found, players receive countdown warnings before the server shuts down. On restart, the updated mods are downloaded before the server comes back up.

```env
MOD_UPDATE_CHECK=true     # set to false to disable
MOD_CHECK_INTERVAL=10m    # how often to poll Steam (Xh, Xm, or Xs)
RCON_PASSWORD=yourpassword  # required for in-game warnings
```

The watcher makes a single batched API request for all mods regardless of collection size. Steam's limit is 100,000 calls/day; at the 10-minute default this uses ~144 calls/day. On HTTP 429 the interval backs off exponentially (doubles each time, capped at 1 hour) and resets on success.

### Server Properties

Any `PZ_INI_Key=Value` in `.env` maps directly to `Key=Value` in the server `.ini` file:

```env
PZ_INI_Public=true
PZ_INI_PublicName=The Shed
PZ_INI_MaxPlayers=16
PZ_INI_PVP=false
PZ_INI_Map=Muldraugh, KY
```

### Sandbox Variables

Any `PZ_SBX_Key=Value` in `.env` maps to `Key = Value` in `SandboxVars.lua`:

```env
PZ_SBX_Zombies=4        # 1=Insane 2=VeryHigh 3=High 4=Normal 5=Low 6=None
PZ_SBX_FoodLootNew=0.8  # Loot multiplier (0.00 - 4.00)
PZ_SBX_Global=2.0       # Global XP multiplier
PZ_SBX_ZombieRespawn=4  # 4 = never respawn
```

See the [PZ wiki](https://pzwiki.net/wiki/Server_Settings) for the full list of sandbox options and their numeric values.

## Volumes

Two named Docker volumes are created automatically:

| Volume | Mount | Contents |
|---|---|---|
| `pz-server` | `/server` | PZ dedicated server binaries (~3GB) |
| `pz-data` | `/data` | Saves, server config, logs — **back this up** |

To use local bind mounts instead, replace the volume definitions in `docker-compose.yml`:

```yaml
volumes:
  - ./server:/server
  - ./data:/data
```

## Ports

| Port | Protocol | Purpose |
|---|---|---|
| `16261` | UDP | Primary game port |
| `16262` | UDP | Secondary game port (always primary + 1) |
| `27015` | TCP | RCON |

## Updating

**Server binary:** Set `UPDATE_ON_START=true` (default) and restart the container.

**Mods:** Controlled by `UPDATE_MODS`:

| Value | Behaviour |
|---|---|
| `true` | Smart update (default) — checks Steam timestamps, only re-downloads mods that have changed |
| `false` | Skip already-present mods entirely — fastest restarts, no Steam API call |
| `force` | Re-download every mod unconditionally |

The mod update watcher handles updates automatically without manual restarts. See [Mod Update Watcher](#mod-update-watcher).

## Steam Credentials

Anonymous login is used by default. If you hit download errors for specific mods or want to use a Steam account, set credentials in `.env`:

```env
STEAM_USERNAME=your_steam_username
STEAM_PASSWORD=your_steam_password
```
