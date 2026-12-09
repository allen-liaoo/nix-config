{ config, ... }:

# Removes media by rules (e.g. watched, or old and never watched): it collects matching items into a Jellyfin
# collection ("Leaving soon"), then has Sonarr/Radarr delete them after `collection.deleteAfterDays`.
# Sonarr, Radarr, Jellyfin and Seerr are linked automatically (their API keys).
# Rules are declarative only: rule groups not in `nixflix.maintainerr.rules` (e.g. made in the web UI) are deleted
{
  nixflix.maintainerr.enable = true;

  aln.impermanence.dirs = [ config.nixflix.maintainerr.dataDir ]; # part of nixflix.stateDir
}
