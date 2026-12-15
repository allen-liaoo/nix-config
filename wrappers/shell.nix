# fish (with ./fish.nix config) + every tool on PATH with their fish integrations merged.
# Wrappable: `shell.wrap { tools.tmux.module = { ... }; tools.btop.package = ...; integrations.git = { ... }; }`
{ alnPkgs, inputs }:

{
  config,
  lib,
  pkgs,
  ...
}:

let
  nvimx = inputs.nvimx.makeNvimxWithModule pkgs.stdenv.hostPlatform.system {
    nvimx.treesitter.enableAllGrammars = true;
    nvimx.preset.nix.enable = true;
    nvimx.preset.shells.enable = true;
    plugins.coil.thumbnails.enable = true;
  };
in
{
  imports = [ ./fish.nix ];

  tools = lib.mkMerge [
    # mkDefault so `shell.wrap { tools.<name>.package = ...; }` replaces a tool without mkForce
    (lib.mapAttrs (_: p: { package = lib.mkDefault p; }) {
      inherit (alnPkgs)
        btop
        comma
        delta
        direnv
        eza
        fastfetch
        git
        lazygit
        starship
        television
        tmux
        ;

      inherit nvimx;

      # coil.nvim's standalone cli from nvimx's coil plugin
      coil = nvimx.config.plugins.coil.cli.package;

      inherit (pkgs)
        bat
        fd
        fzf
        ripgrep
        just
        nix-your-shell
        claude-code
        ;
    })

    {
      git.module =
        let
          delta = lib.getExe config.tools.delta.package;
        in
        {
          settings.core.pager = delta;
          settings.interactive.diffFilter = "${delta} --color-only";
        };
    }
  ];

  # plain packages have no fishIntegration, so declare theirs here
  integrations = {
    bat.shellAliases.cat = "bat";
    just.abbreviations.js = "just";
    nvimx.env = {
      EDITOR = "nvim";
      VISUAL = "nvim";
    };
    nvimx.shellAliases = {
      v = "nvim";
      vi = "nvim";
      vim = "nvim";
    };
    # coil, then cd to its last directory on exit
    coil.init = ''
      function cl
        set tmp (mktemp -t "coil-cwd.XXXXXX")
        ${lib.getExe config.tools.coil.package} --cwd-file "$tmp" $argv
        if read -z cwd < "$tmp"; and [ -n "$cwd" ]; and [ "$cwd" != "$PWD" ]
          builtin cd -- "$cwd"
        end
        rm -f -- "$tmp"
      end
    '';
    coil.shellAliases = {
      c = "coil";
    };
    nix-your-shell.interactiveInit = "${lib.getExe config.tools.nix-your-shell.package} fish | source";
  };
}
