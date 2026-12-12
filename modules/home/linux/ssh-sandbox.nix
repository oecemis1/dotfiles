{ ... }:
{
  flake.modules.homeManager.linux =
    { pkgs, ... }:
    let
      sshSandbox = pkgs.callPackage ../../../pkgs/ssh-sandbox.nix { };
    in
    {
      home.packages = [ sshSandbox ];

      programs.bash.initExtra = ''
        if [ -z "''${SSH_CONNECTION:-}" ]; then
          ssh() {
            local OPTIND=1 opt destination="" sandbox=yes
            local -a args=("$@")
            while [ "$#" -gt 0 ]; do
              while getopts ':1246ab:c:e:fgi:kl:m:no:p:qstvxAB:CD:E:F:GI:J:KL:MNO:P:Q:R:S:TVw:W:XYy' opt; do
                case "$opt" in
                  D | F | f | G | L | M | N | O | Q | R | S | V | W | w | X | Y | '?' | :) sandbox=no ;;
                esac
              done
              shift "$((OPTIND - 1))"
              OPTIND=1
              if [ -n "$destination" ] || [ "$#" -eq 0 ]; then
                break
              fi
              destination=$1
              shift
            done
            if [ "$sandbox" = yes ] && [ -n "$destination" ]; then
              ssh-sandbox "''${args[@]}"
              return
            fi
            command ssh "''${args[@]}"
          }
        fi
      '';
    };
}
