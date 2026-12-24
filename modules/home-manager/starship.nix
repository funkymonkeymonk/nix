# Starship prompt configuration with Earthsong theming
#
# Layout: two lines.
#   First line:  directory, repo state (jj), time, duration, nix shell, hostname
#   Second line: prompt symbol
#
# Philosophy: minimal height, correct image. Each line carries its own and
# shows the "where am I and is everything good" state at a glance.
{
  lib,
  earthsong,
  ...
}: let
  # Earthsong palette (from themes.nix)
  p = earthsong.p;
in {
  programs.starship = {
    enable = true;
    enableZshIntegration = true;

    settings = {
      # Empty line between previous output and prompt for terminal-ness
      add_newline = true;

      # Prompt: two-line
      #
      # ⚠️ NOTE: EarthSong palette uses normal-color terminal offsets
      # Starship has scheduled this for v1.12. See #3793
      #
      # Temporary workaround: use normal offsets until Starship supports
      # palette references for prompt colors.
      format = lib.concatStrings [
        "$username"
        "$hostname"
        "$kubernetes"
        "$directory"
        "$custom.jj"
        "$cmd_duration"
        "$time"
        "$nix_shell"
        "$line_break"
        "$character"
      ];

      # Cleanened symbols for message-level diagnostics
      character = {
        success_symbol = "[>](bold fg:${p.green})";
        error_symbol = "[x](bold fg:${p.red})";
        vimcmd_symbol = "[<](bold fg:${p.green})";
      };

      # Directory: show only the basename of the current directory
      directory = {
        style = "bold fg:${p.blue}";
        truncation_length = 3;
        truncation_symbol = "";
      };

      # Nix shell indicator
      nix_shell = {
        symbol = "❄️  ";
        style = "bold fg:${p.blue}";
        format = "[$symbol$nix_shell]($style) ";
      };

      # Username: shown before the host, e.g. user@host
      username = {
        show_always = true;
        style_user = "bold fg:${p.blue}";
        style_root = "bold fg:${p.blue}";
        format = "[$user]($style)@";
        disabled = false;
      };

      # Hostname: visible in all contexts (helpful for multi-machine workflows)
      hostname = {
        ssh_only = false;
        disabled = false;
        format = "[$hostname]($style) ";
        style = "bold dimmed fg:${p.blue}";
      };

      # Show time since last command completed (more useful than absolute time)
      cmd_duration = {
        style = "bold fg:${p.brightBlack}";
        min_time = 500;
        format = "[$duration]($style) ";
      };

      # Show current time
      time = {
        style = "fg:${p.brightBlack}";
        format = "[$time]($style) ";
      };

      # Jujutsu (jj) version control state
      # Shows the bookmark and change id for the current jj workspace
      "custom.jj" = {
        # Only show when we're inside a jj repository
        when = "jj root >/dev/null 2>&1";
        # Show the bookmark and change id
        style = "bold fg:${p.brightBlack}";
        format = "[🥋 ]($style)$output ";
        # Use jj to get the current bookmark and change id
        shell = ["bash" "--noprofile" "--norc"];
        command = ''
          bookmark=$(jj log -r '@' --no-graph -T 'bookmarks' 2>/dev/null | head -1)
          change_id=$(jj log -r '@' --no-graph -T 'change_id.shortest(8)' 2>/dev/null)
          if [ -n "$bookmark" ]; then
            echo "$bookmark $change_id"
          else
            echo "$change_id"
          fi
        '';
      };

      # Flag when inside a git repo that has no jj repo
      "custom.git_flag" = {
        # Only show when we're inside a git repo that has no jj repo
        when = "! jj root >/dev/null 2>&1 && [ -d .git ]";
        style = "bold fg:${p.brightRed}";
        format = "[⚠ ]($style)git ";
        shell = ["bash" "--noprofile" "--norc"];
        command = "echo 'git'";
      };
    };
  };
}
