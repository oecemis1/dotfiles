staging="$1"
shift
trap 'rm -rf "$staging"' EXIT

dns=169.254.1.1
runtime="$XDG_RUNTIME_DIR"

{
  echo "nameserver $dns"
  grep -v '^nameserver' /etc/resolv.conf || true
} > "$staging/resolv.conf"

mkdir -p "$staging/ssh" "$staging/includes"
for name in config config.local; do
  if [ -f "$HOME/.ssh/$name" ]; then
    install -m 600 "$HOME/.ssh/$name" "$staging/ssh/$name"
  fi
done

includes=()
while read -r keyword patterns; do
  if [ "${keyword,,}" != include ]; then
    continue
  fi
  for pattern in $patterns; do
    for path in $pattern; do
      if [ -f "$path" ]; then
        copy="$staging/includes/${#includes[@]}"
        install -m 644 "$path" "$copy"
        includes+=(--ro-bind "$copy" "$path")
      fi
    done
  done
done < /etc/ssh/ssh_config

binds=(
  "${includes[@]}"
  --ro-bind "$staging/wayland" "$runtime/wayland-0"
  --ro-bind "$staging/resolv.conf" "$(readlink -f /etc/resolv.conf)"
  --ro-bind-try /run/nscd /run/nscd
  --ro-bind-try /run/gtransfer /run/gtransfer
  --ro-bind-try "$HOME/.config/kitty" "$HOME/.config/kitty"
  --ro-bind-try "$HOME/.config/fontconfig" "$HOME/.config/fontconfig"
  --bind-try "$HOME/.ssh/known_hosts" "$HOME/.ssh/known_hosts"
)
for link in /run/current-system /run/opengl-driver "$HOME/.nix-profile"; do
  if [ -L "$link" ]; then
    binds+=(--symlink "$(readlink -f "$link")" "$link")
  fi
done
for path in "$staging"/ssh/* "$HOME"/.ssh/*.pub; do
  if [ -f "$path" ]; then
    binds+=(--ro-bind "$path" "$HOME/.ssh/$(basename "$path")")
  fi
done

env_args=(
  --setenv HOME "$HOME"
  --setenv USER "$(id -un)"
  --setenv LOGNAME "$(id -un)"
  --setenv PATH "$KITTY_SSH_PATH"
  --setenv XDG_RUNTIME_DIR "$runtime"
  --setenv WAYLAND_DISPLAY wayland-0
)
if [ -S "${SSH_AUTH_SOCK:-}" ]; then
  binds+=(--ro-bind "$SSH_AUTH_SOCK" "$runtime/ssh-agent")
  env_args+=(--setenv SSH_AUTH_SOCK "$runtime/ssh-agent")
fi
for name in LANG LOCALE_ARCHIVE TZDIR XCURSOR_THEME XCURSOR_SIZE XCURSOR_PATH XDG_DATA_DIRS "${!LC_@}"; do
  if [ -n "${!name:-}" ]; then
    env_args+=(--setenv "$name" "${!name}")
  fi
done

# shellcheck disable=SC2016
hold='ssh "$@"; status=$?; if [ "$status" -eq 255 ]; then printf "\n[ssh exited with status 255, press Enter to close]"; read -r _; fi; exit "$status"'

pasta --quiet --config-net --no-map-gw -t none -u none -T none -U none --dns-forward "$dns" -- \
  bwrap \
  --unshare-user --uid "$(id -u)" --gid "$(id -g)" \
  --unshare-ipc --unshare-pid --unshare-uts --unshare-cgroup-try \
  --die-with-parent --new-session \
  --ro-bind / / \
  --dev /dev \
  --dev-bind-try /dev/dri /dev/dri \
  --proc /proc \
  --tmpfs /tmp \
  --tmpfs /run \
  --tmpfs /nix/var/nix/daemon-socket \
  --tmpfs "$HOME" \
  --perms 0700 --dir "$runtime" \
  --dir "$HOME/.ssh" \
  "${binds[@]}" \
  --clearenv \
  "${env_args[@]}" \
  -- kitty \
  -o allow_remote_control=no \
  -o listen_on=none \
  -o startup_session=none \
  bash -c "$hold" ssh "$@"
