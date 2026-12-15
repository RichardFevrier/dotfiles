{
  pkgs,
  flatpaks,
  globalScripts,
  hostName,
}:

let
  systemInitScript = pkgs.writeShellApplication {
    name = "system-init";
    text = ''
      set -euo pipefail

      ### Flatpak

      ${pkgs.flatpak}/bin/flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

      desired="${flatpaks}"
      installed="''$(${pkgs.flatpak}/bin/flatpak list --app --columns=app,ref,origin | tail -n +1)"

      while IFS= read -r app; do
        if [[ ! "''$installed" == *"''$app"* ]]; then
          ${pkgs.flatpak}/bin/flatpak install --system --noninteractive flathub "''$app"
        fi
      done <<< "''$desired"
    '';
  };

  systemInitService = {
    unitConfig = {
      Description = "system init service";
      ConditionPathExists = "!/var/system-init-hash-${builtins.hashString "sha256" (toString systemInitScript)}";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${systemInitScript}/bin/system-init";
      ExecStartPost = "${pkgs.writeShellApplication {
        name = "system-init-post";
        text = ''
          set -euo pipefail

          ${pkgs.findutils}/bin/find /var/ -maxdepth 1 -type f -name 'system-init-hash-*' -exec ${pkgs.coreutils}/bin/rm -f {} +
          ${pkgs.coreutils}/bin/touch /var/system-init-hash-${builtins.hashString "sha256" (toString systemInitScript)}
        '';
      }}/bin/system-init-post";
    };
    wantedBy = [ "multi-user.target" ];
  };

  systemWeeklyService = {
    unitConfig = {
      Description = "system weekly service";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };
    serviceConfig = {
      Type = "oneshot";
      ExecStart = [
        "${pkgs.writeShellApplication {
          name = "system-upgrade";
          text = ''
            set -euo pipefail

            ${pkgs.nix}/bin/nix flake update --flake /etc/nixos

            rebuild=$(${pkgs.nix}/bin/nix build --print-out-paths --no-link --print-build-logs '/etc/nixos#nixosConfigurations."${hostName}".config.system.build.nixos-rebuild')

            "$rebuild/bin/nixos-rebuild" switch --flake /etc/nixos
          '';
        }}/bin/system-upgrade"
        "${globalScripts.nixGcCleanup}/bin/nix-gc-cleanup /nix/var/nix/profiles/system"
        "${pkgs.nix}/bin/nix-collect-garbage"
      ];
    };
  };

  systemWeeklyTimer = {
    unitConfig = {
      Description = "system weekly timer";
    };
    timerConfig = {
      OnCalendar = "Sat 00:00";
      Persistent = true;
    };
    wantedBy = [ "timers.target" ];
  };

  systemMidnightService = {
    unitConfig = {
      Description = "system midnight service";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.writeShellApplication {
        name = "system-midnight";
        text = ''
          set -euo pipefail

          ### Flatpak

          ${pkgs.flatpak}/bin/flatpak update --assumeyes --noninteractive --system
        '';
      }}/bin/system-midnight";
    };
  };

  systemMidnightTimer = {
    unitConfig = {
      Description = "system midnight timer";
    };
    timerConfig = {
      OnCalendar = "Mon..Sun 00:00";
      Persistent = true;
    };
    wantedBy = [ "timers.target" ];
  };

in
{
  inherit
    systemInitService
    systemWeeklyService
    systemWeeklyTimer
    systemMidnightService
    systemMidnightTimer
    ;
}
