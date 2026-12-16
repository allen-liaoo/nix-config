# A fish wrapper bundling programs (on PATH) and merging their fish integrations
{
  config,
  lib,
  wlib,
  ...
}:

let
  tools = lib.filterAttrs (_: p: p != null) (lib.mapAttrs (_: t: t.package) config.tools);
  active = lib.attrValues (lib.filterAttrs (_: i: i.enable) config.integrations);
  collect = f: lib.mkMerge (map f active);
  joinLines = f: lib.concatStringsSep "\n" (lib.filter (s: s != "") (map f active));
  toolModule = 
    {
      name,
      config,
      options,
      ...
    }:
    {
      options = {
        module = lib.mkOption {
          type = with lib.types; nullOr deferredModule;
          default = null;
          description = ''
            Module applied with `.wrap` to `package`. Unlike a package, definitions from any
            number of places merge, so prefer this over calling `.wrap` on the package directly.
          '';
        };
        package = lib.mkOption {
          type = with lib.types; nullOr package;
          description = ''
            The program. Set to `null` to remove it and its integration; replace it to swap
            the program itself. Reads give it with `module` already applied.
          '';
          # wraps after merging, so reads see the result; reading `module` (another option) can't recurse
          apply =
            p:
            # an undefined nullOr reads as null here, so tell "never given a package" from "set to null"
            if !options.package.isDefined then
              throw "shell: tools.${name} has no package (e.g. a module for a tool that isn't bundled)"
            else if p == null || config.module == null then
              p
            else if p ? wrap then
              p.wrap config.module
            else
              throw "shell: tools.${name}.module is set, but tools.${name}.package is not a wrapper (no .wrap)";
        };
      };
    };
in
{
  imports = [ wlib.wrapperModules.fish ];

  options = {
    tools = lib.mkOption {
      description = "Programs bundled into the shell (put on PATH), keyed by name.";
      type = with lib.types; attrsOf (submodule toolModule);
    };
    integrations = lib.mkOption {
      type = with lib.types; attrsOf (submodule ./fish-integration-type.nix);
      default = { };
      description = ''
        Fish integrations keyed by program name. Defaults to each tool's
        `passthru.fishIntegration`; programs without one are declared here.
      '';
    };
  };

  config = {
    # prepend (runtimePkgs appends), so bundled tools win over same-named ones already on PATH
    prefixVar = [
      [
        "PATH"
        ":"
        (lib.makeBinPath (lib.attrValues tools))
      ]
    ];

    integrations = lib.mkMerge [
      # tools that carry their own integration
      (lib.mapAttrs (_: t: lib.mkIf (t ? fishIntegration) t.fishIntegration) tools)

      # a tool set to null turns its integration off; integrations for programs
      # outside `tools` (e.g. ones from home-manager) stay on
      (lib.genAttrs (lib.attrNames config.tools) (n: {
        enable = lib.mkDefault (tools ? ${n});
      }))
    ];

    env = collect (i: i.env);
    shellAliases = collect (i: i.shellAliases);
    abbreviations = collect (i: i.abbreviations);
    configFile.content = lib.mkAfter ''
      ${joinLines (i: i.init)}
      if status is-interactive
        ${joinLines (i: i.interactiveInit)}
      end
    '';
  };
}
