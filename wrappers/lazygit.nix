{
  settings = {
    gui.tabWidth = 2;
    git.diffRenderers = [{ command = "delta --paging=never --line-numbers"; }];
    customCommands =
      let
        pushSelected = flags: ''
          sh -c '
            head=$(git symbolic-ref -q HEAD)
            git push ${flags} "$(git for-each-ref --format="%(upstream:remotename)" "$head")" {{.SelectedCommit.Hash}}:"$(git for-each-ref --format="%(upstream:remoteref)" "$head")"
          '
        '';
      in
      [
        {
          description = "Push selected commit";
          key = "<alt+p>";
          command = pushSelected "";
          context = "commits";
          output = "log";
        }
        {
          description = "Force push selected commit (with lease)";
          key = "<alt+f>"; # not <alt+shift+p>: tmux sends that as alt+P, which lazygit cannot bind
          command = pushSelected "--force-with-lease";
          context = "commits";
          output = "log";
          prompts = [
            {
              type = "confirm";
              title = "Force push";
              body = ''Force push {{slice .SelectedCommit.Hash 0 7}} "{{.SelectedCommit.Name}}" to upstream (with lease)?'';
            }
          ];
        }
      ];
  };

  fishIntegration.abbreviations = {
    lg = "lazygit";
  };
}
