{ config, ... }:

let
  ns = config.aln.netns.namespaces;
  # rule property ids ([application, property]) from Maintainerr's rules.constants.ts
  jellyfin = {
    dateAdded = [ 6 0 ];
    viewedBy = [ 6 1 ]; # movies: usernames
    watchedEveryEpisode = [ 6 12 ]; # seasons: usernames
    favoritedBy = [ 6 39 ]; # movies
    showFavoritedBy = [ 6 40 ]; # shows
    favoritedByInclParents = [ 6 41 ]; # seasons (show or season favorited)
    # latest play by anyone, including unfinished; for shows and seasons, of any episode
    lastPlayed = [ 6 47 ];
    # unused: view date of the highest-numbered finished episode (not the latest activity), missing until one is
    # finished. Use lastPlayed
    # newestEpisodeViewed = [ 6 13 ];
    # unused: use lastPlayed none for "never played"
    # playAttempts = [ 6 30 ];
  };
  seerr = {
    requestedBy = [ 3 0 ]; # usernames (for seasons: requests covering that season), [] if not requested
    isRequested = [ 3 6 ];
  };
  radarr.remainingDiskGB = [ 1 23 ]; # movies only
  sonarr = {
    showEnded = [ 2 7 ];
    latestSeason = [ 2 13 ];
    monitored = [ 2 9 ]; # seasons: the season's own flag
    remainingDiskGB = [ 2 28 ];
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
  exists.action = "EXISTS"; # lists: not empty
  none.action = "NOT_EXISTS";

  # seasons that can go (joined to the result so far by `join`): not the latest season of a running show (its
  # next episodes are still coming), or the show ended, or the season is unmonitored (e.g. "Abandoned shows")
  seasonCandidates = join: [
    (join sonarr.latestSeason (is false))
    (orRule sonarr.showEnded (is true))
    (orRule sonarr.monitored (is false))
  ];

  # in the "Leaving soon" collection for n days before deletion
  group = g: g // { collection.deleteAfterDays = 7; };
in
{
  nixflix.maintainerr = {
    enable = true;
    bindAddress = ns.maintainerr.address;
    # hide shows whose seasons have all been deleted (folder left behind while Sonarr still has the show)
    settings.forceJellyfinToIgnoreEmptyMediaFolders = true;

    rules = map group [
      {
        name = "Leaving Soon: Watched movies";
        description = "Watched by everyone who requested it (or anyone, if not requested), not played in 7 days, on the server 14+ days; or not played by anyone in 30 days; not a favorite";
        library = "Movies";
        dataType = "movie";
        radarrServerName = "Radarr";
        arrAction = "DELETE"; # Delete Radarr record, files, surrounding folder
        collection.overlayEnabled = true;
        rules =
          section 0 [
            (first seerr.isRequested (is false))
            (andRule jellyfin.viewedBy exists) # finished by someone (lastPlayed counts unfinished)
            (orRule jellyfin.viewedBy (includesAllOf seerr.requestedBy)) # [] (not requested) never matches
            (andRule jellyfin.dateAdded (olderThan 14))
            (andRule jellyfin.lastPlayed (olderThan 7))
            (andRule jellyfin.favoritedBy none)
          ]
          ++ section 1 [
            (orRule jellyfin.lastPlayed (olderThan 30))
            (andRule jellyfin.favoritedBy none)
          ];
      }
      {
        name = "Leaving Soon: Watched seasons";
        description = "Not the latest season of a running show (unless unmonitored), and: fully watched by everyone who requested it (or anyone, if not requested), not played in 7 days, on the server 14+ days; or not played by anyone in 30 days; not a favorite";
        library = "Shows";
        dataType = "season";
        sonarrServerName = "Sonarr";
        arrAction = "DELETE_SHOW_IF_EMPTY"; # Sonarr: unmonitor season, remove show when empty; episode files deleted; surrounding folder deleted (see cleanupLeftoverFolders)
        cleanupLeftoverFolders = true;
        collection.overlayEnabled = true;
        rules =
          section 0 (seasonCandidates first)
          ++ section 1 [
            (andRule seerr.isRequested (is false))
            (andRule jellyfin.watchedEveryEpisode exists) # fully watched by someone
            (orRule jellyfin.watchedEveryEpisode (includesAllOf seerr.requestedBy))
            (andRule jellyfin.dateAdded (olderThan 14))
            (andRule jellyfin.lastPlayed (olderThan 7))
            (andRule jellyfin.favoritedByInclParents none)
          ]
          ++ section 2 (
            seasonCandidates orRule
            ++ [
              (andRule jellyfin.lastPlayed (olderThan 30))
              (andRule jellyfin.favoritedByInclParents none)
            ]
          );
      }
      # Low space (less than 100 GB free): the first section is the disk check, the next ones join it with AND
      {
        name = "Leaving Soon: Unwatched movies (low space)";
        description = "Only while less than 100 GB is free: never played and on the server 40+ days, or not played by anyone (even partly) in 14 days; not a favorite";
        library = "Movies";
        dataType = "movie";
        radarrServerName = "Radarr";
        arrAction = "DELETE";
        rules =
          section 0 [
            (first radarr.remainingDiskGB (number "SMALLER" 100))
          ]
          ++ section 1 [
            (andRule jellyfin.lastPlayed none) # never started...
            (andRule jellyfin.dateAdded (olderThan 40)) # ...and here 40+ days
            (orRule jellyfin.lastPlayed (olderThan 14)) # or abandoned
            (andRule jellyfin.favoritedBy none)
          ];
      }
      {
        name = "Leaving Soon: Unwatched seasons (low space)";
        description = "Only while less than 100 GB is free, not the latest season of a running show (unless unmonitored): never played and on the server 40+ days, or not played by anyone (even partly) in 14 days; not a favorite";
        library = "Shows";
        dataType = "season";
        sonarrServerName = "Sonarr";
        arrAction = "DELETE_SHOW_IF_EMPTY";
        rules =
          section 0 [
            (first sonarr.remainingDiskGB (number "SMALLER" 100))
          ]
          ++ section 1 (seasonCandidates andRule)
          ++ section 2 [
            (andRule jellyfin.lastPlayed none)
            (andRule jellyfin.dateAdded (olderThan 40))
            (orRule jellyfin.lastPlayed (olderThan 14))
            (andRule jellyfin.favoritedByInclParents none)
          ];
      }

      # Stops Sonarr downloading shows nobody follows; their seasons' files are then left to the season groups
      # above, which take unmonitored seasons too. A show someone is caught up on (waiting for new episodes) is
      # kept, but one whose new season sat unwatched for 90 days goes: favorite a show to keep following it
      {
        name = "Leaving Soon: Abandoned shows";
        description = "Running show nobody is caught up on, not played by anyone in 90 days (or never, on the server 90+ days); not a favorite. Unmonitored (no more downloads), files kept";
        library = "Shows";
        dataType = "show";
        sonarrServerName = "Sonarr";
        arrAction = "UNMONITOR";
        rules =
          section 0 [
            (first sonarr.showEnded (is false)) # ended shows don't download anything new
            (andRule jellyfin.dateAdded (olderThan 90))
            (andRule jellyfin.watchedEveryEpisode none) # nobody has watched every episode
            (andRule jellyfin.showFavoritedBy none)
          ]
          ++ section 1 [
            (andRule jellyfin.lastPlayed none)
            (orRule jellyfin.lastPlayed (olderThan 90))
          ];
      }
    ];
  };

  aln.netns.namespaces.maintainerr = {
    id = 8;
    tcpPorts = [ config.nixflix.maintainerr.port ];
    talksTo = [
      "jellyfin"
      "seerr"
      "sonarr"
      "radarr"
    ];
  };
  systemd.services.maintainerr.networkNamespace = "maintainerr";
  systemd.services.maintainerr-setup.after = [ "jellyfin.service" ]; # prevent race condition with jellyfin

  aln.impermanence.dirs = [ config.nixflix.maintainerr.dataDir ]; # part of nixflix.stateDir
}
