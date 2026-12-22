{ pkgs }:
# hyprpaper picks the wallpaper at runtime, so ask it which one is on
# screen; fall back to the default one when it has no answer
pkgs.writeShellScript "active-wallpaper" ''
  read -r _ path < <(hyprctl hyprpaper listactive)
  if [ -f "$path" ]; then
    echo "$path"
  else
    echo "${../../../../assets}/wallpaper.jpg"
  fi
''
