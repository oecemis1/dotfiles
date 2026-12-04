if [ "$#" -eq 0 ]; then
  echo "Usage: kitty-ssh <ssh arguments>..." >&2
  exit 2
fi

: "${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}"
: "${WAYLAND_DISPLAY:?WAYLAND_DISPLAY is not set}"

staging=$(mktemp -d "$XDG_RUNTIME_DIR/kitty-ssh.XXXXXX")

if ! systemd-run --user --scope --collect --quiet --unit="kitty-ssh-${staging##*.}" -- \
  wl-security-context --detach "$staging/wayland" kitty-ssh -- \
  systemd-cat -t kitty-ssh "$KITTY_SSH_SANDBOX" "$staging" "$@"; then
  rm -rf "$staging"
  exit 1
fi
