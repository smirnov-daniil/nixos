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
  source=$(source_snapshot)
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

require_deploy_terminal() {
  if [[ -n ${CI:-} || -n ${GITHUB_ACTIONS:-} || ! -t 0 || ! -t 1 ]]; then
    echo 'Deploy requires a local terminal for confirmation; it is disabled in CI.' >&2
    echo 'Use: devenv --profile tai-lung shell flake-deploy' >&2
    exit 2
  fi
}

deploy_system() {
  local source=$1 node=$2 available_cpus build_cores
  available_cpus=$(nproc)
  build_cores=$((available_cpus * 3 / 4))
  ((build_cores > 0)) || build_cores=1
  local -a build_flags=(--max-jobs 1 --cores "$build_cores")
  printf 'Local build budget: %s/%s CPUs; one build at a time.\n' "$build_cores" "$available_cpus" >&2
  # Keep upstream checks, confirmation, sudo, and rollback behavior intact.
  # Forward private-source overrides to BOTH the client and its Nix subprocesses.
  nix run "path:$source#deploy-rs" --no-write-lock-file "${skinem_input_flags[@]}" "${build_flags[@]}" -- \
    "path:$source#$node.system" --interactive -- \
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
    if [[ $# != 1 || ! $1 =~ ^[a-zA-Z0-9_][a-zA-Z0-9_-]*$ ]]; then
      echo 'Usage: flake-build <package-output>, e.g. environment' >&2
      exit 2
    fi
    build_output "$1" "$1"
    ;;
  host)
    host=${1:-${FLAKE_HOST:-}}
    if [[ $# -gt 1 || ! $host =~ ^[a-zA-Z0-9_][a-zA-Z0-9_-]*$ ||
          -L hosts || -L hosts/$host || -L hosts/$host/default.nix || ! -f hosts/$host/default.nix ]]; then
      echo 'Choose an existing host with flake-host NAME or a devenv host profile.' >&2
      exit 2
    fi
    build_output "nixosConfigurations.$host.config.system.build.toplevel" "host-$host"
    ;;
  deploy|deploy-check)
    node=$(deployment_node "$@")
    [[ $command == deploy ]] && require_deploy_terminal
    source=$(source_snapshot)
    check_deployment "$source" "$node"
    [[ $command == deploy-check ]] || deploy_system "$source" "$node"
    ;;
  *)
    echo 'Usage: bash tools/flake-dev.sh {format [--check]|eval|check|test (--list|CHECK)|build PACKAGE|host HOST|deploy-check [NODE]|deploy [NODE]}' >&2
    exit 2
    ;;
esac
