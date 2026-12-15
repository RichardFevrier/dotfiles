{
  pkgs,
  lib,
  username,
  github,
  globalScripts,
}:

let
  userInitScript = pkgs.writeShellApplication {
    name = "${username}-init";
    text = ''
      set -euo pipefail

      ### Chezmoi

      ${pkgs.coreutils}/bin/mkdir -p ~/.config/chezmoi
      ${pkgs.curl}/bin/curl -L https://raw.githubusercontent.com/${github}/dotfiles/main/dot_config/chezmoi/chezmoi.yaml -o ~/.config/chezmoi/chezmoi.yaml
      ${pkgs.chezmoi}/bin/chezmoi init --apply ${github} && ${pkgs.chezmoi}/bin/chezmoi update

      ### Micro

      if [ -f ~/.config/micro/plug/list.txt ]; then
        ${pkgs.coreutils}/bin/cat ~/.config/micro/plug/list.txt | ${pkgs.findutils}/bin/xargs ${pkgs.micro}/bin/micro -plugin install
      fi

      ### Yazi

      PATH=${pkgs.git}/bin:$PATH ${pkgs.yazi}/bin/ya pkg install
    '';
  };

  userInitService = {
    Unit = {
      Description = "${username} init service";
      ConditionPathExists = "!/home/${username}/.var/${username}-init-hash-${builtins.hashString "sha256" (toString userInitScript)}";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${userInitScript}/bin/${username}-init";
      ExecStartPost = "${pkgs.writeShellApplication {
        name = "${username}-init-post";
        text = ''
          set -euo pipefail

          ${pkgs.findutils}/bin/find /home/${username}/.var/ -maxdepth 1 -type f -name '${username}-init-hash-*' -exec ${pkgs.coreutils}/bin/rm -f {} +
          ${pkgs.coreutils}/bin/touch /home/${username}/.var/${username}-init-hash-${builtins.hashString "sha256" (toString userInitScript)}
        '';
      }}/bin/${username}-init-post";
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };

  userWeeklyService = {
    Unit = {
      Description = "${username} weekly service";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = [
        "${globalScripts.nixGcCleanup}/bin/nix-gc-cleanup /home/${username}/.local/state/nix/profiles/profile"
        "${pkgs.nix}/bin/nix-collect-garbage"
      ];
    };
  };

  userWeeklyTimer = {
    Unit = {
      Description = "${username} weekly timer";
    };
    Timer = {
      OnCalendar = "Sun 00:00";
      Persistent = true;
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };

  userStartupService = {
    Unit = {
      Description = "${username} startup service";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.writeShellApplication {
        name = "${username}-startup";
        text = ''
          set -euo pipefail

          ### Flatpak

          ${pkgs.flatpak}/bin/flatpak override \
            --user \
            --env=TZ=Europe/Paris \
            --nodevice=all \
            --nofilesystem=host \
            --nofilesystem=home \
            --nofilesystem=/home/${username}/.ssh \
            --nofilesystem=/home/${username}/.gnupg \
            --no-talk-name=org.freedesktop.Flatpak

          ### Bitwarden

          BITWARDEN_PATH="/home/${username}/.var/app/com.bitwarden.desktop"

          DATA="$BITWARDEN_PATH/config/Bitwarden/data.json"
          content=$(${pkgs.jq}/bin/jq '
            .["global_desktopSettings_trayEnabled"] = true |
            .["global_desktopSettings_closeToTray"] = true |
            .["global_desktopSettings_startToTray"] = true |
            .["global_desktopSettings_openAtLogin"] = true |
            .["global_desktopSettings_sshAgentEnabled"] = true
          ' "$DATA")
          echo "$content" > "$DATA"
        '';
      }}/bin/${username}-startup";
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };

  userMidnightService = {
    Unit = {
      Description = "${username} midnight service";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.writeShellApplication {
        name = "${username}-midnight";
        text = ''
          set -euo pipefail

          ### Micro

          ${pkgs.micro}/bin/micro -plugin update

          ### Yazi

          ${pkgs.yazi}/bin/ya pkg upgrade
        '';
      }}/bin/${username}-midnight";
    };
  };

  userMidnightTimer = {
    Unit = {
      Description = "${username} midnight timer";
    };
    Timer = {
      OnCalendar = "Mon..Sun 00:00";
      Persistent = true;
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };
in
{
  inherit
    userInitService
    userWeeklyService
    userWeeklyTimer
    userStartupService
    userMidnightService
    userMidnightTimer
    ;
}
