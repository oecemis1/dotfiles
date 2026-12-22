{
  config,
  pkgs,
  lib,
  ...
}:
let
  lock = "systemctl --user start hyprlock.service";
in
{
  services.hypridle = {
    enable = true;

    settings = {
      # hyprctl dispatch takes lua syntax since hyprland 0.56
      general = {
        lock_cmd = lock;
        before_sleep_cmd = "loginctl lock-session";
        after_sleep_cmd = "hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'";
      };

      listener = [
        {
          timeout = 300;
          on-timeout = lock;
        }
        {
          timeout = 301;
          on-timeout = "hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'";
          on-resume = "hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'";
        }
        # Uncomment if you want suspend after 9 minutes
        # {
        #   timeout = 540;  # 9 minutes
        #   on-timeout = "systemctl suspend";
        # }
      ];
    };
  };
}
