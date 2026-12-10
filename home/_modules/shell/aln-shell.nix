# fish + tools from alnpkgs (config.aln.pkgs.aln.shell), specialized by the modules here
# through `aln.shell.module` (re-themed tools, extra integrations, ...)
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.aln.shell;
in
{
  options.aln.shell = {
    module = lib.mkOption {
      type = lib.types.deferredModule;
      default = { };
      description = ''
        Module applied with `config.aln.pkgs.aln.shell.wrap`: customize `tools.<name>.module`, replace or
        remove `tools.<name>.package`, add `integrations`, etc.
        Any module may define it, e.g. `integrations.zellij.abbreviations.zj = "zellij";`.
      '';
    };
    package = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      default = config.aln.pkgs.aln.shell.wrap cfg.module;
      description = "The final shell. Its tools are at `.configuration.tools.<name>.package`.";
    };
  };

  config = {
    # tools are also installed, for programs started outside fish and for completions
    home.packages = [
      cfg.package
    ]
    ++ lib.pipe cfg.package.configuration.tools [
      (lib.mapAttrs (_: t: t.package))
      (lib.filterAttrs (_: p: p != null))
      lib.attrValues
    ];

    aln.de.mimeApps.default.textEditor = cfg.package.configuration.tools.nvimx.package;

    # fish as login shell breaks system, so use bash and launch fish if parent process is not fish
    # see: https://nixos.wiki/wiki/Fish#Setting_fish_as_your_shell
    programs.bash.enable = true;
    programs.bash.initExtra = ''
      if [[ $(${pkgs.procps}/bin/ps --no-header --pid=$PPID --format=comm) != "fish" && -z ''${BASH_EXECUTION_STRING} ]]
      then
        # home-manager's fish sourced these itself; the packaged fish inherits them from here
        . "${config.home.sessionVariablesPackage}/etc/profile.d/hm-session-vars.sh"
        shopt -q login_shell && LOGIN_OPTION='--login' || LOGIN_OPTION=""
        exec ${lib.getExe cfg.package} $LOGIN_OPTION
      fi
    '';
  };
}
