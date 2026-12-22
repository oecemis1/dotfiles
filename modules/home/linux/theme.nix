{ ... }:
{
  flake.modules.homeManager.linux =
    { config, pkgs, ... }:
    let
      colors = config.colorScheme.colors;
      themeName = "ColorScheme";

      stylesheet =
        gtkVersion:
        pkgs.writeText "${themeName}-${gtkVersion}.css" ''
          @import url("file://${pkgs.adw-gtk3}/share/themes/adw-gtk3-dark/${gtkVersion}/gtk.css");

          @define-color accent_color ${colors.accent};
          @define-color accent_bg_color ${colors.accent};
          @define-color accent_fg_color ${colors.crust};
          @define-color destructive_color ${colors.red};
          @define-color destructive_bg_color ${colors.red};
          @define-color destructive_fg_color ${colors.crust};
          @define-color success_color ${colors.green};
          @define-color success_bg_color ${colors.green};
          @define-color success_fg_color ${colors.crust};
          @define-color warning_color ${colors.yellow};
          @define-color warning_bg_color ${colors.yellow};
          @define-color warning_fg_color ${colors.crust};
          @define-color error_color ${colors.red};
          @define-color error_bg_color ${colors.red};
          @define-color error_fg_color ${colors.crust};
          @define-color window_bg_color ${colors.base};
          @define-color window_fg_color ${colors.text};
          @define-color view_bg_color ${colors.base};
          @define-color view_fg_color ${colors.text};
          @define-color headerbar_bg_color ${colors.crust};
          @define-color headerbar_fg_color ${colors.text};
          @define-color headerbar_border_color ${colors.text};
          @define-color headerbar_backdrop_color ${colors.crust};
          @define-color sidebar_bg_color ${colors.crust};
          @define-color sidebar_fg_color ${colors.text};
          @define-color sidebar_backdrop_color ${colors.crust};
          @define-color secondary_sidebar_bg_color ${colors.crust};
          @define-color secondary_sidebar_fg_color ${colors.text};
          @define-color secondary_sidebar_backdrop_color ${colors.crust};
          @define-color card_fg_color ${colors.text};
          @define-color dialog_bg_color ${colors.surface0};
          @define-color dialog_fg_color ${colors.text};
          @define-color popover_bg_color ${colors.surface0};
          @define-color popover_fg_color ${colors.text};
          @define-color thumbnail_bg_color ${colors.surface0};
          @define-color thumbnail_fg_color ${colors.text};
          @define-color panel_bg_color ${colors.crust};
          @define-color panel_fg_color ${colors.text};

          menubar.chromium {
            background-color: @headerbar_bg_color;
          }

          headerbar.chromium label.title,
          menubar.chromium label.title {
            color: mix(@headerbar_fg_color, @headerbar_bg_color, 0.35);
          }

          window.background.chromium {
            background-color: ${colors.surface0};
          }
        '';

      colorSchemeTheme = pkgs.linkFarm "color-scheme-gtk-theme" {
        "share/themes/${themeName}/gtk-3.0/gtk.css" = stylesheet "gtk-3.0";
        "share/themes/${themeName}/gtk-4.0/gtk.css" = stylesheet "gtk-4.0";
      };
    in
    {
      home.packages = with pkgs; [
        dracula-theme
        dracula-icon-theme
      ];

      gtk = {
        enable = true;
        colorScheme = "dark";
        theme = {
          package = colorSchemeTheme;
          name = themeName;
        };
        iconTheme = {
          package = pkgs.dracula-icon-theme;
          name = "Dracula";
        };
        cursorTheme = {
          package = pkgs.dracula-theme;
          name = "Dracula-cursors";
          size = 25;
        };
      };

      qt = {
        enable = true;
        # the modern native Qt GTK3 plugin ("gtk" meant legacy qtstyleplugins)
        platformTheme.name = "gtk3";
      };

      home.pointerCursor = {
        enable = true;
        gtk.enable = true;
        name = "Dracula-cursors";
        package = pkgs.dracula-theme;
        size = 10;
      };
    };
}
