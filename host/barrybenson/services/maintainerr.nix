{ config, ... }:

# Removes media by rules: it collects matching items into a Jellyfin collection ("Leaving soon"), then has
# Sonarr/Radarr delete them after `collection.deleteAfterDays`.
# Sonarr, Radarr, Jellyfin and Seerr are linked automatically (their API keys).
# Rules are declarative only: rule groups not in `nixflix.maintainerr.rules` (e.g. made in the web UI) are deleted
let
  # rule property ids ([application, property]) from Maintainerr's rules.constants.ts (v3.32.0)
  jellyfin = {
    dateAdded = [ 6 0 ];
    viewedBy = [ 6 1 ]; # movies: usernames
    watchedEveryEpisode = [ 6 12 ]; # seasons: usernames
    favoritedBy = [ 6 39 ]; # movies
    favoritedByInclParents = [ 6 41 ]; # seasons (show or season favorited)
    lastPlayed = [ 6 47 ]; # including unfinished
    newestEpisodeViewed = [ 6 13 ];
    playAttempts = [ 6 30 ];
  };
  seerr = {
    requestedBy = [ 3 0 ]; # usernames (for seasons: requests covering that season), [] if not requested
    isRequested = [ 3 6 ];
  };
  radarr.remainingDiskGB = [ 1 23 ];
  sonarr = {
    showEnded = [ 2 7 ];
    latestSeason = [ 2 13 ];
  };

  # Each section is evaluated left to right: an OR rule adds matching items, an AND rule drops the rest.
  # An item with a missing value (e.g. never played) drops out of an AND rule.
  # The first rule of a later section joins it to the result so far (andRule/orRule)
  first = firstVal: rule: { inherit firstVal; } // rule;
  andRule = firstVal: rule: first firstVal rule // { operator = "0"; };
  orRule = firstVal: rule: first firstVal rule // { operator = "1"; };
  section = n: map (r: r // { section = n; });
  # date before N days ago
  olderThan = n: {
    action = "BEFORE";
    customVal = {
      ruleTypeId = 0;
      value = toString (n * 86400);
    };
  };
  is = b: {
    action = "EQUALS";
    customVal = {
      ruleTypeId = 3;
      value = if b then "1" else "0";
    };
  };
  number = action: n: {
    inherit action;
    customVal = {
      ruleTypeId = 0;
      value = toString n;
    };
  };
  includesAllOf = lastVal: {
    action = "CONTAINS_ALL";
    inherit lastVal;
  };
  none.action = "NOT_EXISTS";

  # in the "Leaving soon" collection for 14 days before deletion
  group = g: g // { collection.deleteAfterDays = 14; };
in
{
  nixflix.maintainerr = {
    enable = true;
    # hide shows whose seasons have all been deleted (folder left behind while Sonarr still has the show)
    settings.forceJellyfinToIgnoreEmptyMediaFolders = true;

    # Multiple users, requesting through Seerr: an item is removed once everyone who requested it has watched it
    # (not requested: once someone has), nobody has played it for 30 days, and it's been on the server 60+ days.
    # So a requester who never watches can't keep it forever, it's also removed once nobody has played it for
    # 180 days
    rules = map group [
      {
        name = "Watched movies";
        description = "Watched by everyone who requested it (or anyone, if not requested), not played in 30 days, on the server 60+ days; or not played by anyone in 180 days; not a favorite";
        library = "Movies";
        dataType = "movie";
        radarrServerName = "Radarr";
        arrAction = "DELETE"; # removed from Radarr and the Seerr request cleared, so it can be requested again
        rules =
          section 0 [
            (first seerr.isRequested (is false))
            (orRule jellyfin.viewedBy (includesAllOf seerr.requestedBy))
            (andRule jellyfin.dateAdded (olderThan 60))
            (andRule jellyfin.lastPlayed (olderThan 30))
            (andRule jellyfin.favoritedBy none)
          ]
          ++ section 1 [
            (orRule jellyfin.lastPlayed (olderThan 180))
            (andRule jellyfin.favoritedBy none)
          ];
      }
      {
        name = "Watched seasons";
        description = "Not the latest season of a running show, and: fully watched by everyone who requested it (or anyone, if not requested), not watched in 30 days, on the server 60+ days; or not watched by anyone in 180 days; not a favorite";
        library = "Shows";
        dataType = "season";
        sonarrServerName = "Sonarr";
        arrAction = "UNMONITOR_DELETE_EXISTING"; # season unmonitored and its files deleted, the show stays
        rules =
          section 0 [
            (first sonarr.latestSeason (is false))
            (orRule sonarr.showEnded (is true))
          ]
          ++ section 1 [
            (andRule seerr.isRequested (is false))
            (orRule jellyfin.watchedEveryEpisode (includesAllOf seerr.requestedBy))
            (andRule jellyfin.dateAdded (olderThan 60))
            (andRule jellyfin.newestEpisodeViewed (olderThan 30))
            (andRule jellyfin.favoritedByInclParents none)
          ]
          ++ section 2 [
            (orRule sonarr.latestSeason (is false))
            (orRule sonarr.showEnded (is true))
            (andRule jellyfin.newestEpisodeViewed (olderThan 180))
            (andRule jellyfin.favoritedByInclParents none)
          ];
      }
      {
        name = "Unwatched movies (low space)";
        description = "Never played, on the server 180+ days, only while less than 100 GB is free";
        library = "Movies";
        dataType = "movie";
        radarrServerName = "Radarr";
        arrAction = "DELETE";
        rules = section 0 [
          (first radarr.remainingDiskGB (number "SMALLER" 100))
          (andRule jellyfin.dateAdded (olderThan 180))
          (andRule jellyfin.playAttempts (number "EQUALS" 0))
          (andRule jellyfin.favoritedBy none)
        ];
      }
    ];
  };

  aln.impermanence.dirs = [ config.nixflix.maintainerr.dataDir ]; # part of nixflix.stateDir
}
