{ pkgs, ... }:
let
  activeWallpaper = import ./active-wallpaper.nix { inherit pkgs; };

  linkWallpaper = pkgs.writeShellScript "chrome-wallpaper" ''
    ${pkgs.coreutils}/bin/ln -sfn "$(${activeWallpaper})" "$1/background.jpg"
  '';
in
{
  systemd.user.services.chrome-wallpaper = {
    Unit = {
      Description = "Link the active wallpaper as the Chrome new tab background";
      After = [ "hyprpaper.service" ];
      ConditionPathIsDirectory = "%h/.config/google-chrome/Default";
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${linkWallpaper} %h/.config/google-chrome/Default";
    };
  };

  systemd.user.timers.chrome-wallpaper = {
    Unit = {
      Description = "chrome-wallpaper timer";
      PartOf = [ "graphical-session.target" ];
    };
    Timer = {
      OnActiveSec = "10s";
      OnUnitActiveSec = "5min";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
