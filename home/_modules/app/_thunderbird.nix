{
  lib,
  config,
  ...
}:

lib.mkIf config.aln.app.enable {
  programs.thunderbird = {
    enable = true;
    profiles.default = {
      isDefault = true;
    };
  };

  aln.de.mimeApps.custom.thunderbird = {
    package = config.programs.thunderbird.package;
    mimeTypes = [ "x-scheme-handler/mailto" ];
  };
}
