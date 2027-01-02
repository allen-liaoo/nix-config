{
  config,
  lib,
  pkgs,
  ...
}:

let
  tmux = "${config.package}/bin/tmux";

  # split a pane, then even out only the row (h) / column (v) the new pane landed in.
  # So spread only if the pane already sat in a same-direction cell, read off #{window_layout}
  # (JSON: containers have "t": "h" (side by side) or "v" (stacked) and children "c").
  splitEven = pkgs.writeShellScript "tmux-split-even" ''
    dir=$1 pane=$2 path=$3
    parent=$(${tmux} display -p -t "$pane" '#{window_layout}' \
      | ${lib.getExe pkgs.jq} -r --arg p "$pane" '.. | objects | select(any(.c[]?; .I == $p)) | .t')
    new=$(${tmux} split-window -"$dir" -t "$pane" -c "$path" -P -F '#{pane_id}') || exit
    if [ "$parent" = "$dir" ]; then ${tmux} select-layout -t "$new" -E; fi
  '';
in
{
  options.theme = lib.mkOption {
    type = with lib.types; either package str;
    default = pkgs.tmuxPlugins.nord;
    description = ''
      A tmux theme plugin (sourced as a plugin), or a path to a tmux conf file with
      colors (sourced last). Paths may be out of store (pass a string, not a nix path).
    '';
  };

  config = {
    sourceSensible = true;
    terminal = "tmux-256color";
    terminalOverrides = ",*:RGB"; # outer terminal supports truecolor
    escapeTime = 0;
    historyLimit = 50000;
    modeKeys = "vi";
    statusKeys = "vi";
    vimVisualKeys = true; # copy mode: v = begin selection, y = yank
    mouse = true;
    aggressiveResize = true;

    # plugin scripts (sensible, yank, themes) call `tmux`; without it on PATH they silently do nothing.
    # Prepended so a different tmux version on PATH can't be picked up instead.
    prefixVar = [
      [
        "PATH"
        ":"
        "${config.package}/bin"
      ]
    ];

    plugins = with pkgs.tmuxPlugins; [
      yank # yank to system clipboard
      resurrect
      mode-indicator # PREFIX / COPY / SYNC / NORMAL in status
    ]
    ++ lib.optional (lib.isDerivation config.theme) config.theme;

    configBefore = ''
      set -g renumber-windows on
      set -g set-clipboard on

      # let the kitty graphics protocol through to the terminal,
      # and track pane focus and window switches so images show only where they belong
      set -gq allow-passthrough on
      set -g visual-activity off
      set -g focus-events on

      # pass modified keys (e.g. C-S-h) through to apps as CSI u instead of collapsing them to C-h
      set -s extended-keys on
      set -s extended-keys-format csi-u
      set -as terminal-features ',*kitty*:extkeys'

      set -g prefix None

      bind -n -N "Window left" \
        M-H previous-window
      bind -n -N "Pane (or window) left" \
        M-h if -F "#{pane_at_left}" previous-window "select-pane -L"
      bind -n -N "Pane down" \
        M-j select-pane -D
      bind -n -N "Pane up" \
        M-k select-pane -U
      bind -n -N "Pane (or window) right" \
        M-l if -F "#{pane_at_right}" next-window "select-pane -R"
      bind -n -N "Window right" \
        M-L next-window
      bind -n -N "Pane (or window) left" \
        M-Left if -F "#{pane_at_left}" previous-window "select-pane -L"
      bind -n -N "Window left" \
        M-S-Left previous-window
      bind -n -N "Pane down" \
        M-Down select-pane -D
      bind -n -N "Pane up" \
        M-Up select-pane -U
      bind -n -N "Pane right (or next window)" \
        M-Right if -F "#{pane_at_right}" next-window "select-pane -R"
      bind -n -N "Window right" \
        M-S-Right next-window
      bind -n -N "Split vertically (evens its row)" \
        'M-\' run "${splitEven} h #{pane_id} #{q:pane_current_path}"
      bind -n -N "Split horizontally (evens its column)" \
        M-- run "${splitEven} v #{pane_id} #{q:pane_current_path}"

      # Alt+</> (above) shift the window one slot left/right when at the edge; Alt+m inserts it after window N (0: at the start)
      # `run -C` expands #{pane_id}: without -s, swap-pane would
      # move the marked pane (if any) instead of the current one
      bind -n -N "Swap pane left (or move window left)" \
        'M-<' if -F "#{pane_at_left}" \
        { swap-window -d -t -1 } { run -C 'swap-pane -d -s #{pane_id} -t "{left-of}"' }
      bind -n -N "Swap pane right (or move window right)" \
        'M->' if -F "#{pane_at_right}" \
        { swap-window -d -t +1 } { run -C 'swap-pane -d -s #{pane_id} -t "{right-of}"' }
      bind -n -N "Swap pane up" \
        'M-{' if -F "#{!:#{pane_at_top}}" \
        { run -C 'swap-pane -d -s #{pane_id} -t "{up-of}"' }
      bind -n -N "Swap pane down" \
        'M-}' if -F "#{!:#{pane_at_bottom}}" \
        { run -C 'swap-pane -d -s #{pane_id} -t "{down-of}"' }
      bind -n -N "Move pane to its own window" \
        M-B break-pane
      bind -n -N "Zoom pane" \
        M-z resize-pane -Z
      bind -n -N "Kill pane" \
        M-x kill-pane

      # resize: Alt+r then h/j/k/l or arrows (repeatable within repeat-time, Esc to stop).
      ${lib.concatStrings (
        lib.mapAttrsToList
          (key: dir: ''
            bind -T resize -r -N "Resize pane ${dir}" \
              ${key} resize-pane -${lib.toUpper (lib.substring 0 1 dir)} 5
          '')
          {
            h = "left";
            j = "down";
            k = "up";
            l = "right";
            Left = "left";
            Down = "down";
            Up = "up";
            Right = "right";
          }
      )}
      bind -n -N "Resize mode (h/j/k/l)" \
        M-r switch-client -T resize
      bind -T resize Escape switch-client -T root

      # windows: new ones go right after the current one and keep the current directory.
      bind -n -N "New window" \
        M-c new-window -a -c "#{pane_current_path}"
      ${lib.concatMapStrings (i: ''
        bind -n -N "Window ${toString i}" \
          M-${toString i} select-window -t :=${toString i}
      '') (lib.range 1 9)}
      bind -n -N "Last window" \
        M-Tab last-window
      bind -n -N "Move window after window N (0: to start)" \
        M-m command-prompt -p "move after window (0 = start):" \
        { if -F "#{==:%1,0}" { move-window -b -t ":^" } { move-window -a -t ":=%1" } }
      bind -n -N "Rename window" \
        M-, command-prompt -I "#W" { rename-window -- "%%" }
      bind -n -N "Window picker" \
        M-w choose-tree -Zw
      bind -n -N "Kill window" \
        M-X confirm-before -p "kill window #W? (y/n)" kill-window

      # sessions
      bind -n -N "Session picker" \
        M-s choose-tree -Zs
      bind -n -N "New session" \
        M-N new-session
      bind -n -N "Previous session" \
        'M-(' switch-client -p
      bind -n -N "Next session" \
        'M-)' switch-client -n
      bind -n -N "Rename session" \
        'M-.' command-prompt -I "#S" { rename-session -- "%%" }
      bind -n -N "Detach" \
        M-q detach-client

      # misc
      bind -n -N "Copy mode" \
        M-v copy-mode
      bind -n -N "Command prompt" \
        M-\; command-prompt
      bind -n -N "List key bindings" \
        M-? list-keys -N -T root

      # status line: layout lives here, colours are named so a theme only sets these (terminal palette names)
      set -g @bar_bg default # transparent bar
      set -g @bar_text black # text on coloured segments
      set -g @bar_fg white
      set -g @muted brightblack
      set -g @accent cyan
      set -g @session blue
      set -g @alert yellow
      set -g @normal green

      set -g @nord_tmux_show_status_content 0 # nord: colours only, skip its layout

      setw -g monitor-activity on
      set -g status-left-length 20
      set -g status-right-length 80
      set -g window-status-separator ""

      # mode-indicator: precedence is any pane mode > synchronized panes > normal (no prefix, see above)
      set -g @mode_indicator_copy_prompt " COPY "
      set -g @mode_indicator_sync_prompt " SYNC "
      set -g @mode_indicator_empty_prompt " NORMAL "
      set -g @mode_indicator_copy_mode_style "fg=#{@bar_text},bg=#{@alert},bold"
      set -g @mode_indicator_sync_mode_style "fg=#{@bar_text},bg=#{@alert},bold"
      set -g @mode_indicator_empty_mode_style "fg=#{@bar_text},bg=#{@normal},bold"
      set -g @mode_color "#{?pane_in_mode,#{@alert},#{?pane_synchronized,#{@alert},#{@normal}}}"
      set -g status-left "#{tmux_mode_indicator}#[fg=#{E:@mode_color},bg=#{@bar_bg}]"

      # unattached sessions (attached ones are visible in their own terminals), then the current session
      set -g status-right "\
      #[fg=#{@muted}]#{S:#{?session_attached,,#{session_name} }}\
      #[fg=#{@session}]#[fg=#{@bar_text},bg=#{@session},bold] #S "

      # windows with activity or a bell get alert-coloured text.
      # window-status-{current,activity,bell}-style (underscore/reverse by default) apply to the whole
      # entry and would invert the separators, so every segment clears attributes with `none`.
      # the bar is transparent, so each leading notch is the inverse divider in the segment colour
      set -g window-status-format "\
      #[none,fg=#{@muted},bg=#{@bar_bg}]\
      #[none,fg=#{?#{||:#{window_activity_flag},#{window_bell_flag}},#{@alert},#{@bar_fg}},bg=#{@muted}] #I #W #F \
      #[none,fg=#{@muted},bg=#{@bar_bg}]"
      set -g window-status-current-format "\
      #[none,fg=#{@accent},bg=#{@bar_bg}]\
      #[none,fg=#{@bar_text},bg=#{@accent}] #I #W #F \
      #[none,fg=#{@accent},bg=#{@bar_bg}]"

      # sensible's prefix R reloads ~/.tmux.conf; reload the packaged config instead
      bind -n -N "Reload config" \
        M-R source-file ${config.constructFiles.generatedConfig.path} \; display "Reloaded tmux config (immutable)"

      # unnamed (all-digit) sessions are killed once nothing is attached; renaming one aren't
      set-hook -g session-created 'set -F destroy-unattached "#{?#{s/[0-9]//:session_name},off,on}"'
      set-hook -g session-renamed 'set -F destroy-unattached "#{?#{s/[0-9]//:session_name},off,on}"'
    '';

    configAfter =
      lib.optionalString (!lib.isDerivation config.theme) ''
        source-file -q "${config.theme}"
      ''
      + ''
        # themes set a bar background; keep it transparent.
        set -gF status-style "bg=default,fg=#{@bar_fg}"
      '';
  };
}
