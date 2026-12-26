if [ -n "${AGENT_KEYS_SPEC:-}" ]; then
  spec="$AGENT_KEYS_SPEC"
  if [ ! -f "$spec" ]; then
    echo "${0##*/}: spec not found: $spec" >&2
    exit 2
  fi
  spec="$(realpath -- "$spec")"
else
  dir="$PWD"
  while [ ! -f "${dir%/}/secretspec.toml" ]; do
    if [ "$dir" = / ]; then
      echo "${0##*/}: secretspec.toml not found above $PWD, set AGENT_KEYS_SPEC" >&2
      exit 2
    fi
    dir="$(dirname -- "$dir")"
  done
  spec="${dir%/}/secretspec.toml"
fi
export AGENT_KEYS_SPEC="$spec"

usage() {
  echo "usage: agent-keys list" >&2
  echo "       agent-keys run <profile> [--] <command...>" >&2
  echo "       agent-keys check <profile>..." >&2
  echo "       agent-keys set <profile> <NAME>" >&2
  exit 2
}
action="${1:-}"
[ $# -gt 0 ] && shift
reason=()
if [ -n "${SECRETSPEC_REASON:-}" ]; then
  reason=(--reason "$SECRETSPEC_REASON")
fi
if ! command -v secretspec >/dev/null; then
  echo "agent-keys: secretspec not found in PATH" >&2
  exit 127
fi
case "$action" in
  list)
    awk '
      /^\[profiles\./ { profile = $0; gsub(/^\[profiles\.|\]$/, "", profile); next }
      /^\[/ { profile = "" }
      profile != "" && /=/ { names[profile] = names[profile] " " $1 }
      END { for (profile in names) print profile ":" names[profile] }
    ' "$spec" | sort
    ;;
  run)
    [ $# -ge 2 ] || usage
    profile="$1"
    shift
    if [ "$1" = "--" ]; then shift; fi
    [ $# -ge 1 ] || usage
    exec secretspec -f "$spec" run -P "$profile" "${reason[@]}" -- "$@"
    ;;
  check)
    [ $# -ge 1 ] || usage
    status=0
    for profile in "$@"; do
      secretspec -f "$spec" check -P "$profile" "${reason[@]}" </dev/null || status=1
    done
    exit "$status"
    ;;
  set)
    [ $# -eq 2 ] || usage
    exec secretspec -f "$spec" set -P "$1" "${reason[@]}" "$2"
    ;;
  *)
    usage
    ;;
esac
