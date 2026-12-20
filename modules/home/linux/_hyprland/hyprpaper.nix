{ ... }:
{
  services.hyprpaper = {
    enable = true;

    settings = {
      splash = false;

      wallpaper = [
        {
          monitor = "*";
          path = "${../../../../assets}";
          order = "random";
          timeout = 86400;
        }
      ];
    };
  };
}
