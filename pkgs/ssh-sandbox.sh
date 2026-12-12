: "${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}"

staging=$(mktemp -d "$XDG_RUNTIME_DIR/ssh-sandbox.XXXXXX")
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
  --ro-bind "$staging/resolv.conf" "$(readlink -f /etc/resolv.conf)"
  --ro-bind-try /run/nscd /run/nscd
  --ro-bind-try /run/gtransfer /run/gtransfer
  --bind-try "$HOME/.ssh/known_hosts" "$HOME/.ssh/known_hosts"
)
if [ -L /run/current-system ]; then
  binds+=(--symlink "$(readlink -f /run/current-system)" /run/current-system)
fi
for path in "$staging"/ssh/* "$HOME"/.ssh/*.pub; do
  if [ -f "$path" ]; then
    binds+=(--ro-bind "$path" "$HOME/.ssh/$(basename "$path")")
  fi
done

env_args=(
  --setenv HOME "$HOME"
  --setenv USER "$(id -un)"
  --setenv LOGNAME "$(id -un)"
  --setenv PATH "$SSH_SANDBOX_PATH"
  --setenv XDG_RUNTIME_DIR "$runtime"
  --setenv TERM "${TERM:-dumb}"
)
if [ -S "${SSH_AUTH_SOCK:-}" ]; then
  binds+=(--ro-bind "$SSH_AUTH_SOCK" "$runtime/ssh-agent")
  env_args+=(--setenv SSH_AUTH_SOCK "$runtime/ssh-agent")
fi
for name in LANG LOCALE_ARCHIVE TZDIR COLORTERM "${!LC_@}"; do
  if [ -n "${!name:-}" ]; then
    env_args+=(--setenv "$name" "${!name}")
  fi
done

pasta --quiet --config-net --no-map-gw -t none -u none -T none -U none --dns-forward "$dns" -- \
  bwrap \
  --unshare-user --uid "$(id -u)" --gid "$(id -g)" \
  --unshare-ipc --unshare-pid --unshare-uts --unshare-cgroup-try \
  --die-with-parent \
  --ro-bind / / \
  --dev /dev \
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
  -- ssh "$@"
