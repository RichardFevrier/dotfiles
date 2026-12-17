if status is-interactive
    set -l nix_bash /run/current-system/sw/bin/bash

    if test -x $nix_bash
        function bash --wraps=$nix_bash --inherit-variable nix_bash
            $nix_bash $argv
        end
    end
end
