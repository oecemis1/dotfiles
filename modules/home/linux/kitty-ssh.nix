{ ... }:
{
  flake.modules.homeManager.linux =
    { pkgs, ... }:
    let
      kittySsh = pkgs.callPackage ../../../pkgs/kitty-ssh.nix { };
    in
    {
      home.packages = [ kittySsh ];

      programs.bash.initExtra = ''
        if [ "$TERM" = "xterm-kitty" ] && [ -n "''${WAYLAND_DISPLAY:-}" ] && [ -z "''${SSH_CONNECTION:-}" ]; then
          ssh() {
            local OPTIND=1 opt destination="" tty=auto
            local -a args=("$@")
            while [ "$#" -gt 0 ]; do
              while getopts ':1246ab:c:e:fgi:kl:m:no:p:qstvxAB:CD:E:F:GI:J:KL:MNO:P:Q:R:S:TVw:W:XYy' opt; do
                case "$opt" in
                  t) tty=yes ;;
                  f | G | N | n | O | Q | s | T | V | W | '?' | :) tty=no ;;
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
            if [ -n "$destination" ] && [ -t 0 ] && [ -t 1 ] &&
              { [ "$tty" = yes ] || { [ "$tty" = auto ] && [ "$#" -eq 0 ]; }; }; then
              kitty-ssh "''${args[@]}" && exit
            fi
            command ssh "''${args[@]}"
          }
        fi
      '';
    };
}
