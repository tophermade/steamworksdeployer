# steam deploy

this folder is a starter package you can copy into any game root.

expected game layout:

- `GAME_NAME/windows`
- `GAME_NAME/linux`
- `GAME_NAME/deploy-steam.bat`
- `GAME_NAME/steam-deploy.config.json`
- `GAME_NAME/templates/...`

## one-time setup

1. copy this `GAME_NAME` package into your real game folder root.
2. edit `steam-deploy.config.json` and set:
   - `steam_username` (or keep using env var)
   - `steam_password` (or keep using env var)
   - `app_id`
   - each `depot_id`
   - depot path mappings
   - optional `set_live`
3. set credentials in environment variables:
   - `steam_password` (only needed if not set in config)
   - optional `steam_guard_code`
4. if your sdk is not at `C:\apps\steamworks-sdk`, set:
   - `steamworks_sdk_path`

## usage

from the game root:

`deploy-steam.bat`

useful options:

- `deploy-steam.bat --dry-run`
- `deploy-steam.bat --preview`
- `deploy-steam.bat --set-live beta`
- `deploy-steam.bat --desc "build 2026-02-23"`
- `deploy-steam.bat --sdk-path "D:\tools\steamworks-sdk"`

## config reference

`steam-deploy.config.json` fields:

- `app_id` (number): steam app id.
- `steam_username` (string): steam username for uploads. if `steam_username` env var is set, it overrides config.
- `steam_password` (string): steam password for uploads. if `steam_password` env var is set, it overrides config.
- `build_description` (string): appears in steam build history.
- `set_live` (string): optional branch to set live.
- `preview` (boolean): when true, build is preview-only.
- `content_root` (string): relative or absolute folder used as depot content root.
- `build_output` (string): relative or absolute folder for steam build cache and logs.
- `depots` (array): one item per depot.

depot object fields:

- `name` (string): label only.
- `depot_id` (number): steam depot id.
- `local_path` (string): file mask relative to `content_root` (example: `windows/*`).
- `depot_path` (string): target install path inside depot (usually `.`).
- `recursive` (boolean): include subfolders.
- `exclude` (array of strings): optional exclusion patterns.

## notes

- generated vdf files are written to `.steam-deploy/generated`.
- dry-run generates vdf files and validates config without uploading.
- script resolves paths from its own location, so current working directory does not matter.
