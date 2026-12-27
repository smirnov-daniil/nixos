#!/usr/bin/env bash
set -euo pipefail

cd "${DEVENV_ROOT:-$(dirname "${BASH_SOURCE[0]}")/..}"
export FLAKE_DEV_ROOT="$PWD"

source_snapshot() {
  nix eval --impure --raw --expr \
    '(import ./tools/_sources.nix).snapshot (builtins.getEnv "FLAKE_DEV_ROOT")'
}

skinem_input_flags=()
if [[ -n ${FLAKE_SKINEM_SOURCE:-} && ${1:-} != format ]]; then
  if [[ $FLAKE_SKINEM_SOURCE != /* || ! -f $FLAKE_SKINEM_SOURCE/flake.nix ]]; then
    echo 'FLAKE_SKINEM_SOURCE must be an absolute path to a skinem flake checkout.' >&2
    exit 2
  fi
  private_source=$(FLAKE_DEV_ROOT="$FLAKE_SKINEM_SOURCE" source_snapshot)
  echo 'Using a local skinem snapshot. It may differ from flake.lock.' >&2
  skinem_input_flags=(--override-input skinem "path:$private_source")
fi

format_nix() {
  local files
  files=$(nix eval --impure --json --expr \
    '(import ./tools/_sources.nix).nixFiles (builtins.toPath (builtins.getEnv "FLAKE_DEV_ROOT"))')
  printf '%s' "$files" | jq --raw-output0 '.[]' | xargs -0 -r alejandra "$@"
}

build_output() {
  local attribute=$1 link=$2 source
  source=${3:-$(source_snapshot)}
  mkdir -p .devenv/builds
  nix build "path:$source#$attribute" --no-write-lock-file --show-trace \
    "${skinem_input_flags[@]}" --out-link "$PWD/.devenv/builds/$link"
}

deployment_node() {
  local node=${1:-${FLAKE_HOST:-}}
  if [[ $# -gt 1 || ! $node =~ ^[a-zA-Z0-9_][a-zA-Z0-9_-]*$ ]]; then
    echo 'Choose one deploy node explicitly or with a host profile, e.g. tai-lung.' >&2
    exit 2
  fi
  printf '%s' "$node"
}

check_deployment() {
  local source=$1 node=$2
  # Resolve the actual activation derivation, not just a similarly named host.
  # No builds, SSH, activation, or hand-written copies of deploy-rs defaults.
  nix eval --json "path:$source#deploy.nodes.$node" \
    --no-write-lock-file --option allow-import-from-derivation false \
    "${skinem_input_flags[@]}" --apply 'node: {
      inherit (node) hostname;
      sshUser = node.sshUser or null;
      interactiveSudo = node.interactiveSudo or null;
      sshOpts = node.sshOpts or [];
      activation = node.profiles.system.path.drvPath;
    }'
}

require_sudo_terminal() {
  if [[ ! -t 0 || ! -t 1 ]]; then
    echo 'Interactive sudo requires a local terminal.' >&2
    echo 'Use: devenv --profile tai-lung shell flake-deploy' >&2
    exit 2
  fi
}

deploy_route() {
  local source=$1 node=$2 target=$3 mode=$4 address=$5 settings host port user probe method
  if [[ $node != tai-lung ]]; then
    [[ $mode == auto ]] || { echo 'Explicit SSH routes require tai-lung.' >&2; exit 2; }
    return
  fi
  host=$(jq -er '.hostname' <<<"$target")
  probe="$(dirname "${BASH_SOURCE[0]}")/deploy_route.py"
  settings=$(nix eval --json "path:$source#nixosConfigurations.$node.config" \
    --no-write-lock-file --option allow-import-from-derivation false \
    "${skinem_input_flags[@]}" --apply 'cfg: let
      inherit (cfg.sanctum) domain nginx;
      ssh = nginx.sshOverTls;
    in {
      inherit domain;
      mesh = cfg.features.mesh.link;
      user = cfg.preferences.user.name;
      port = ssh.sshPort;
      publicPort = if nginx.enable && ssh.enable && ssh.plainSsh then nginx.httpsPort else null;
    }')
  method=$(jq -r '.mesh.directIPv4Probe // ""' <<<"$settings")
  if [[ $mode != ssh && -z $address ]] && ! jq -e --arg host "$host" '.mesh.endpoint == $host' <<<"$settings" >/dev/null; then
    echo 'No matching mesh endpoint. Choose --lan IP or --ssh explicitly.' >&2
    exit 2
  fi
  if [[ $mode == auto ]]; then
    address=$(python3 -B "$probe" "$host" auto "" "" "$method")
    if [[ -n $address ]]; then
      route_flags=(--fast-connection true)
      echo "OpenSSH over mesh: $host directly via $address; fastConnection=true." >&2
    else
      echo "OpenSSH over mesh: $host; no confirmed direct LAN path, using normal transfers." >&2
    fi
    return
  fi

  user=$(jq -er '.user' <<<"$settings")
  local opts="-i ~/.ssh/server -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o ForwardAgent=no"
  if [[ $mode == lan ]]; then
    user=$(jq -er '.sshUser' <<<"$target")
    opts=$(jq -er '.sshOpts | join(" ")' <<<"$target")
    port=$(jq -er '.port' <<<"$settings")
    address=$(python3 -B "$probe" "$host" lan "$address" "$port" "$method")
    route_flags=(--fast-connection true --hostname "$address" "--ssh-opts=$opts")
    echo "LAN SSH: $user@$address:$port; fastConnection=true." >&2
  else
    address=$(jq -er '.domain' <<<"$settings")
    port=$(jq -er '.publicPort' <<<"$settings") || { echo 'Public SSH multiplexing is disabled.' >&2; exit 2; }
    echo "OpenSSH: $user@$address:$port; interactive sudo." >&2
    route_flags=(--hostname "$address" --ssh-user "$user" --interactive-sudo true "--ssh-opts=-p $port $opts")
  fi
}

deploy_system() {
  local source=$1 node=$2 available_cpus build_cores
  available_cpus=$(nproc)
  build_cores=$((available_cpus * 3 / 4))
  ((build_cores > 0)) || build_cores=1
  local -a build_flags=(--max-jobs 1 --cores "$build_cores")
  printf 'Local build budget: %s/%s CPUs; one build at a time.\n' "$build_cores" "$available_cpus" >&2
  # Keep upstream checks, sudo, and rollback behavior intact.
  # Forward private-source overrides to BOTH the client and its Nix subprocesses.
  nix run "path:$source#deploy-rs" --no-write-lock-file "${skinem_input_flags[@]}" "${build_flags[@]}" -- \
    "path:$source#$node.system" "${route_flags[@]}" -- \
    --no-write-lock-file --show-trace "${skinem_input_flags[@]}" "${build_flags[@]}"
}

command=${1:-help}
shift || true
case "$command" in
  format) format_nix "$@" ;;
  eval|check)
    flags=()
    # No hidden builds during evaluation, even on a runner with a cold store.
    [[ $command == eval ]] && flags+=(--no-build --option allow-import-from-derivation false)
    source=$(source_snapshot)
    nix flake check "path:$source" --no-write-lock-file --show-trace \
      "${skinem_input_flags[@]}" "${flags[@]}"
    ;;
  test)
    if [[ $# != 1 || ( $1 != --list && ! $1 =~ ^[a-zA-Z0-9_][a-zA-Z0-9_-]*$ ) ]]; then
      echo 'Usage: flake-test --list | flake-test CHECK' >&2
      exit 2
    fi
    system=$(nix eval --impure --raw --expr builtins.currentSystem)
    if [[ $1 == --list ]]; then
      source=$(source_snapshot)
      nix eval --json "path:$source#checks.$system" --no-write-lock-file \
        --option allow-import-from-derivation false "${skinem_input_flags[@]}" \
        --apply builtins.attrNames | jq -r '.[]'
    else
      build_output "checks.$system.$1" "check-$1"
    fi
    ;;
  build)
    if [[ $# == 0 && ${FLAKE_HOST:-} =~ ^(tai-lung|slade)$ ]]; then
      set -- "$FLAKE_HOST"
    fi
    if [[ $# != 1 || ! $1 =~ ^[a-zA-Z0-9_][a-zA-Z0-9_-]*$ ]]; then
      echo 'Usage: flake-build <package-output>, e.g. environment' >&2
      exit 2
    fi
    case "$1" in
      slade) build_output slade-firmware slade-firmware ;;
      tai-lung) build_output "nixosConfigurations.$1.config.system.build.toplevel" "host-$1" ;;
      *) build_output "$1" "$1" ;;
    esac
    ;;
  host)
    host=${1:-${FLAKE_HOST:-}}
    if [[ $# -gt 1 || ! $host =~ ^[a-zA-Z0-9_][a-zA-Z0-9_-]*$ ||
          -L hosts || -L hosts/$host || -L hosts/$host/default.nix || ! -f hosts/$host/default.nix ]]; then
      echo 'Choose an existing host with flake-host NAME or a devenv host profile.' >&2
      exit 2
    fi
    source=$(source_snapshot)
    routers=$(nix eval --json "path:$source#openwrtConfigurations" --no-write-lock-file \
      "${skinem_input_flags[@]}" --apply 'builtins.attrNames')
    platform=$(jq -er --arg host "$host" 'if index($host) then "openwrt" else "nixos" end' <<<"$routers")
    if [[ $platform == openwrt ]]; then
      if [[ $host != slade ]]; then
        echo "No firmware target for OpenWrt host $host." >&2
        exit 2
      fi
      build_output slade-firmware slade-firmware "$source"
    else
      build_output "nixosConfigurations.$host.config.system.build.toplevel" "host-$host" "$source"
    fi
    ;;
  upgrade)
    if [[ ${1:-} == slade ]]; then
      shift
    elif [[ ${FLAKE_HOST:-} != slade ]]; then
      echo 'Only Slade supports flake-upgrade.' >&2
      exit 2
    fi
    if [[ -n ${CI:-} || -n ${GITHUB_ACTIONS:-} || $# -lt 1 || $# -gt 2 || ! -f $1 || ( $# == 2 && $2 != --apply ) ]]; then
      echo 'Outside CI use: flake-upgrade slade SIGNED_IMAGE [--apply]' >&2
      exit 2
    fi
    build_output rd05-release rd05-release
    build_output rd05-slade rd05-slade
    build_output rd05-home-lan rd05-home-lan
    exec python3 -I "$DEVENV_ROOT/packages/rd05/slade/deploy.py" upgrade "$@"
    ;;
  deploy|deploy-check|deploy-route)
    mode=auto
    address=""
    route_flags=()
    if [[ $command != deploy-check && ${1:-} == --ssh ]]; then
      mode=ssh
      shift
    elif [[ $command != deploy-check && ${1:-} == --lan ]]; then
      mode=lan
      shift
      if [[ ${1:-} == *.* ]]; then
        address=$1
        shift
      fi
    fi
    node=$(deployment_node "$@")
    if [[ $node == slade ]]; then
      if [[ $mode != auto ]]; then
        echo 'Run Slade commands directly on Gru without Tai Lung route flags.' >&2
        exit 2
      fi
      if [[ $command == deploy-check ]]; then
        source=$(source_snapshot)
        nix eval --raw "path:$source#rd05-slade.drvPath" --no-write-lock-file \
          --option allow-import-from-derivation false "${skinem_input_flags[@]}"
        echo
        exit 0
      fi
      if [[ -n ${CI:-} || -n ${GITHUB_ACTIONS:-} ]]; then
        echo 'Slade SSH is disabled in CI.' >&2
        exit 2
      fi
      build_output rd05-slade rd05-slade
      build_output rd05-home-lan rd05-home-lan
      args=()
      if [[ $command == deploy ]]; then args+=(--apply); fi
      exec python3 -I "$DEVENV_ROOT/packages/rd05/slade/deploy.py" settings "${args[@]}"
    fi
    if [[ $command == deploy ]]; then
      if [[ -n ${CI:-} || -n ${GITHUB_ACTIONS:-} ]]; then
        echo 'Deployment is disabled in CI.' >&2
        exit 2
      fi
      [[ $mode != ssh ]] || require_sudo_terminal
    fi
    source=$(source_snapshot)
    target=$(check_deployment "$source" "$node")
    if [[ $command == deploy && $mode != ssh ]] && jq -e '.interactiveSudo == true' <<<"$target" >/dev/null; then
      require_sudo_terminal
    fi
    if [[ $mode == auto ]]; then
      printf '%s\n' "$target"
    fi
    if [[ $command != deploy-check ]]; then
      deploy_route "$source" "$node" "$target" "$mode" "$address"
      [[ $command == deploy-route ]] || deploy_system "$source" "$node"
    fi
    ;;
  *)
    echo 'Usage: bash tools/flake-dev.sh {format [--check]|eval|check|test (--list|CHECK)|build PACKAGE|host HOST|upgrade slade IMAGE [--apply]|deploy-check [NODE]|deploy-route [--ssh|--lan [IP]] [NODE]|deploy [--ssh|--lan [IP]] [NODE]}' >&2
    exit 2
    ;;
esac
