{ config, ... }:

# Plain fish config: no knowledge of other programs (see pkgs/shell for that)
{
  # also read ~/.config/fish (universal variables, history, fish_config saves);
  # the packaged config is sourced after it
  flags."--no-config" = false;

  # resolves to this wrapper, so a re-wrapped fish (e.g. `shell`) points at itself; tmux inherits it
  env.SHELL = config.wrapperPaths.placeholder;

  abbreviations = {
    c = "cd";
  };

  configFile.content = ''
    # disable fish greeting
    set fish_greeting
    # disable command not found
    function fish_command_not_found; end

    fish_default_key_bindings

    # Alt+h/l/s and Alt+arrows taken by terminal multiplexer; have them on Alt+Shift
    bind alt-H __fish_man_page
    bind alt-L __fish_list_current_token
    bind alt-S 'for cmd in sudo doas please run0; if command -q $cmd; fish_commandline_prepend $cmd; break; end; end'
    bind alt-shift-left prevd-or-backward-word
    bind alt-shift-right nextd-or-forward-word
    bind alt-shift-up history-token-search-backward
    bind alt-shift-down history-token-search-forward

    set fish_cursor_default block
    set fish_cursor_insert block blink

    # n dots = go up (n-1) dirs: ... = cd ../../
    function multicd
      echo cd (string repeat -n (math (string length -- $argv[1]) - 1) ../)
    end
    abbr --add dotdot --regex '^\.\.+$' --function multicd

    # choose theme based on environment variable
    function apply-my-theme --on-variable=fish_theme
      fish_config theme choose $fish_theme
    end
  '';
}
