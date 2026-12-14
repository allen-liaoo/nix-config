## Network
+ Reserve barrybenson's IP (`hosts.barrybenson.lan.ip` in `topology/config.nix`) in the router's DHCP settings.
+ Don't hand out barrybenson as a DNS server in the router's DHCP settings: its dnsmasq (`host/_modules/wireguard/dns.nix`) only
  answers WireGuard peers.
+ Forward UDP 51820 (WireGuard) on the router to barrybenson. Nothing else is forwarded: every service is only
  reachable over WireGuard.
+ WireGuard peers: set `DNS = <hosts.barrybenson.wireguard.ip>` (barrybenson's dnsmasq) while the tunnel is up, for the names below.
  NixOS clients get this from `aln.wireguard`.
+ Service names, for WireGuard peers only:
  + `http://<service>.bb.lan` for every service
  + `https://jellyfin.allenl.xyz`, `https://seerr.allenl.xyz`: a wildcard certificate from Let's Encrypt by
    DNS-01 through Cloudflare (the ddns token), so no port is forwarded for it

### Going public
To make Jellyfin and Seerr reachable from the internet: forward TCP 443 on the router to barrybenson, and set
`public = true` in `services/arr/caddy.nix`. The certificate and URLs stay the same.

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
