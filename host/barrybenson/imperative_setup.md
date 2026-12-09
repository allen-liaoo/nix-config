## Network
+ Reserve barrybenson's IP (`192.168.0.174`, hardcoded in `services/dns.nix`) in the router's DHCP settings.
+ Set barrybenson's IP as the router's DHCP primary DNS server and leave the secondary empty: clients don't treat
  the secondary as a fallback, and one that doesn't know the local names makes them fail at random.
+ Service names: `http://<service>.barrybenson.lan` (dnsmasq, `services/dns.nix`).

## Media services
Managed by nixflix (`services/`), which also configures the services and links them to each other through their
APIs (indexers, download client, Jellyfin libraries/plugins/users, Seerr).
State lives in `/var/lib/nixflix/<service>` (persisted), media in `/srv/media`: downloads in
`downloads/torrent/<category>`, library in `library/{tv,movies}`.

+ Create the secrets nixflix reads, in `secrets/host/barrybenson/nixflix.yaml`
  (`sops secrets/host/barrybenson/nixflix.yaml`); nixflix applies them on start, nothing is set in the web UIs:
  + `sonarr_api_key`, `radarr_api_key`, `prowlarr_api_key`, `jellyfin_api_key`: `openssl rand -hex 16`
  + `seerr_api_key`: `uuidgen | base64`
  + `jellyfin_admin_password`: Jellyfin's `admin` user (hidden from the login screen, type the name), which
    Seerr also logs in with
  + `assrt_api_token`: from the [assrt.net](https://assrt.net) user panel (Chinese subtitles)
+ Jellyfin: other users are added in the dashboard; they log in to Seerr with their Jellyfin account.
