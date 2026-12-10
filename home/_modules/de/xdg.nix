{
  lib,
  pkgs,
  config,
  options,
  ...
}:

let
  cfg = config.aln.de;

  mimeTypes = prefix: suffixes: map (s: "${prefix}/${s}") suffixes;

  # each role's MIME types before additions from other modules
  roleMimes = {
    browser = mimeTypes "x-scheme-handler" [
      "about"
      "http"
      "https"
    ];
    imgViewer = mimeTypes "image" [
      "avif"
      "bmp"
      "gif"
      "heic"
      "ico"
      "jpeg"
      "png"
      "svg+xml"
      "tiff"
      "webp"
    ];
    vidViewer = mimeTypes "video" [
      "3gp"
      "3gpp"
      "avi"
      "m4v"
      "mkv"
      "mov"
      "mp2t"
      "mp4"
      "mpeg"
      "ogg"
      "webm"
      "wmv"
    ];
    audioPlayer = mimeTypes "audio" [
      "mpeg"
      "mp3"
      "wav"
      "ogg"
      "opus"
      "flac"
      "aac"
      "m4a"
      "aiff"
      "wma"
      "amr"
      "alac"
      "mid"
      "midi"
      "x-midi"
      "x-wav"
      "x-aiff"
    ];
    # also the fallback for code: most code types are subclasses of text/plain, whose default
    # applies when a type has none of its own
    textEditor = mimeTypes "text" [
      "plain"
      "csv"
      "tsv"
      "html"
      "xml"
      "xhtml+xml"
      "json"
      "yaml"
      "x-yaml"
      "toml"
      "markdown"
      "x-markdown"
      "rfc822"
      "rtf"
      "sh"
      "x-sh"
    ];
    docViewer = [ "application/pdf" ];
    fileManager = [ "inode/directory" ];
    archiveManager = [ "application/zip" ];
  };

  # the package providing an app, and its desktop entry
  appModule =
    { config, ... }:
    {
      options = {
        package = lib.mkOption {
          type = lib.types.package;
          description = "Package providing the application and its desktop entry. Added to `home.packages`.";
        };
        desktop = lib.mkOption {
          type = lib.types.str;
          default = "${config.package.meta.mainProgram or (lib.getName config.package)}.desktop";
          defaultText = lib.literalExpression ''"''${package.meta.mainProgram}.desktop"'';
          example = "org.gnome.Loupe.desktop";
          description = "Desktop entry id, i.e. the file name under the package's share/applications.";
        };
      };
    };

  mimeTypesOption = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    example = [ "x-scheme-handler/discord" ];
    description = "MIME types this application is the default for.";
  };

  # either a bare package (desktop entry derived from it) or { package; desktop; ... }
  appType =
    modules:
    lib.types.coercedTo lib.types.package (package: { inherit package; }) (
      lib.types.submodule ([ appModule ] ++ modules)
    );

  roleAppType =
    role:
    appType [
      {
        options.mimeTypes = mimeTypesOption;
        # a definition rather than a default, so definitions elsewhere add to it (lib.mkForce replaces it)
        config.mimeTypes = roleMimes.${role};
      }
    ];

  # required options (default roles, terminal) are only read when their app is set, so a missing one
  # fails the assertion below, which names it, rather than erroring wherever it's first read. A role
  # can be defined without its app, e.g. by a module only adding mimeTypes
  hasApp = opt: lib.any (d: lib.isDerivation d || d ? package) opt.definitions;
  requiredOpts =
    lib.mapAttrs' (
      role: opt: lib.nameValuePair "aln.de.mimeApps.default.${role}" opt
    ) options.aln.de.mimeApps.default
    // {
      "aln.de.terminal" = options.aln.de.terminal;
    };
  missing = lib.attrNames (lib.filterAttrs (_: opt: !hasApp opt) requiredOpts);

  defaultApps = lib.mapAttrs (_: opt: opt.value) (
    lib.filterAttrs (_: hasApp) options.aln.de.mimeApps.default
  );
  terminal = lib.optional (hasApp options.aln.de.terminal) cfg.terminal;
  mimeApps = lib.attrValues defaultApps ++ lib.attrValues cfg.mimeApps.custom;
  apps = mimeApps ++ terminal;
in
{
  # the default one goes in xdg-terminals.list (xdg-terminal-exec spec which launches desktop entries with Terminal=true
  options.aln.de.terminal = lib.mkOption {
    type = appType [ ];
    description = ''
      Default terminal, set by the module configuring it. Required when `aln.de.enable` is true.
      Either a package or `{ package; desktop; }` when the desktop entry isn't `<mainProgram>.desktop`.
    '';
  };

  options.aln.de.mimeApps = {
    # required when aln.de.enable: each must be set by the module configuring that app
    default = lib.mapAttrs (
      role: mimes:
      lib.mkOption {
        type = roleAppType role;
        description = ''
          Default application for the `${role}` MIME types, set by the module configuring that app.
          Either a package or `{ package; desktop; }` when the desktop entry isn't `<mainProgram>.desktop`.
          `mimeTypes` starts as ${lib.concatStringsSep ", " (map (m: "`${m}`") mimes)};
          definitions add to it, `lib.mkForce` replaces it.
        '';
        example = lib.literalExpression ''{ mimeTypes = [ "x-scheme-handler/slack" ]; }'';
      }
    ) roleMimes;

    custom = lib.mkOption {
      type = lib.types.attrsOf (appType [ { options.mimeTypes = mimeTypesOption; } ]);
      default = { };
      example = lib.literalExpression ''
        {
          vesktop = {
            package = config.programs.vesktop.package;
            mimeTypes = [ "x-scheme-handler/discord" ];
          };
        }
      '';
      description = ''
        Default applications for MIME types outside the `default` roles, keyed by app name.
        Same as a `default` role, but `mimeTypes` starts empty and must be set.
      '';
    };
  };

  config = lib.mkIf config.aln.de.enable {
    assertions = map (name: {
      assertion = false;
      message = "${name} must be set when aln.de.enable is true (set it from the module configuring that app)";
    }) missing;

    # mimeapps.list and xdg-terminals.list only name desktop entries; HM's xdg modules don't install
    # anything. An entry is only found if its package's share/applications is in XDG_DATA_DIRS, i.e.
    # installed into the profile, which also puts its binary on PATH for the entry's (usually bare)
    # Exec=. Otherwise the opener silently falls back to another handler. Installed here so setting an
    # app can't name an entry that doesn't exist; apps their own module already installs are harmless
    # duplicates.
    home.packages = map (app: app.package) apps;

    xdg = {
      mime.enable = true;
      mimeApps = {
        enable = true;
        defaultApplications = lib.mkMerge (
          map (app: lib.genAttrs app.mimeTypes (_: app.desktop)) mimeApps
        );
      };

      terminal-exec = {
        enable = true;
        settings.default = map (app: app.desktop) terminal;
      };

      portal = {
        enable = true;
        config.niri = {
          default = [
            "gnome"
            "gtk"
          ];
          "org.freedesktop.impl.portal.Settings" = [ "gnome" ];
          "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
          "org.freedesktop.impl.portal.FileChooser" = [ "termfilechooser" "gtk" ];
        };
        extraPortals = with pkgs; [
          xdg-desktop-portal-gnome
          xdg-desktop-portal-gtk
          xdg-desktop-portal-termfilechooser
        ];
        xdgOpenUsePortal = true;
      };

      userDirs = { # enable per user
        createDirectories = true;
        setSessionVariables = true;
      };
    };

    services.gnome-keyring = {
      enable = true;
      components = [ "secrets" ];
    };
  };
}
