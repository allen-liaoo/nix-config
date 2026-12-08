## Network
+ Reserve barrybenson's IP in the router's DHCP settings.
+ mDNS names: `http://<service>.barrybenson.local`. Linux clients using nss-mdns `mdns4_minimal`.

## Media services
Managed by nixflix (`services/`), which also configures the services and links them to each other through their
APIs (indexers, download client, Jellyfin libraries/plugins, Seerr), so there is no setup in the web UIs.
State lives in `/var/lib/nixflix/<service>` (persisted), media in `/srv/media`: downloads in
`downloads/torrent/<category>`, library in `library/{tv,movies}`.

+ Secrets: create `secrets/host/barrybenson/nixflix.yaml` (`sops secrets/host/barrybenson/nixflix.yaml`) with
  + `sonarr_api_key`, `radarr_api_key`, `prowlarr_api_key`, `jellyfin_api_key`: `openssl rand -hex 16`
  + `seerr_api_key`: `uuidgen | base64`
  + `sonarr_password`, `radarr_password`, `prowlarr_password`: web UI login (user = service name), only asked
    outside the LAN
  + `jellyfin_admin_password`: Jellyfin's `admin` user (hidden from the login screen, type the name); Seerr
    logs in to Jellyfin with it too
  + `assrt_api_token`: from the [assrt.net](https://assrt.net) user panel (Chinese subtitles)
+ Jellyfin: other users are added in the dashboard; they log in to Seerr with their Jellyfin account.
