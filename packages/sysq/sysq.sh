set -eu
umask 077

model="${SYSQ_MODEL:-}"
model_explicit=0
[ -z "$model" ] || model_explicit=1
mode="ask"
return_file="${SYSQ_COMMAND_FILE:-}"
return_interactive=0
use_web=0
verbosity="brief"
interactive=0
tmpdir=""
backend_pid=""

backend() {
  python3 '@codexClient@' "$@"
}

usage() {
  printf '%s\n' \
    'Usage: sysq [--model MODEL] [--web] [--refresh] [--brief|--teach] [QUESTION...]' \
    '       sysq explain [--return-file PATH] COMMAND...' \
    '       sysq fix|safer|nix|error [TEXT...]' \
    '       sysq last' \
    '       sysq history QUERY...' \
    '       sysq new' \
    '       sysq context' \
    '       sysq models' \
    '       sysq model [MODEL]' \
    '       sysq init zsh' \
    '       sysq doctor' \
    '' \
    'Model: --model, then SYSQ_MODEL, then the saved selection.' \
    'Run sysq model to choose and save an available Codex model.' \
    'Use sysq new before changing --web for an existing thread.' \
    '--refresh is accepted for compatibility: every request is a fresh turn.'
}

die() {
  printf 'sysq: %s\n' "$*" >&2
  exit 1
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --model)
      [ "$#" -ge 2 ] && [ -n "$2" ] || die '--model requires MODEL'
      model=$2
      model_explicit=1
      shift 2
      ;;
    --web)
      use_web=1
      shift
      ;;
    --refresh)
      shift
      ;;
    --brief)
      verbosity="brief"
      shift
      ;;
    --teach)
      verbosity="teach"
      shift
      ;;
    --return-file)
      [ "$#" -ge 2 ] && [ -n "$2" ] || die '--return-file requires a path'
      return_file=$2
      return_interactive=1
      shift 2
      ;;
    explain)
      mode="explain"
      shift
      ;;
    fix|safer|nix|error)
      mode=$1
      shift
      ;;
    last)
      mode="last"
      shift
      ;;
    history)
      mode="history"
      shift
      ;;
    context|model|models|doctor)
      mode=$1
      shift
      ;;
    new)
      mode="new"
      shift
      ;;
    init)
      [ "${2:-}" = "zsh" ] || die 'supported shell: zsh'
      printf '_sysq_executable=%q\n' "$(realpath -- "${BASH_SOURCE[0]}")"
      cat '@zshIntegration@'
      exit 0
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      break
      ;;
    -*)
      die "unknown option: $1"
      ;;
    *)
      break
      ;;
  esac
done

state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/sysq"
cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/sysq"
session_file="$state_dir/session.json"
model_file="$cache_dir/model"
if [ -z "$model" ] && [ -r "$model_file" ]; then
  model=$(<"$model_file")
fi
model=${model#openai-codex/}

list_models() {
  local available catalog
  available=$(backend models </dev/null) || die 'could not list Codex models; check Codex authentication and configuration'
  mkdir -p -- "$cache_dir"
  catalog=$(mktemp "$cache_dir/models.XXXXXXXX")
  printf '%s\n' "$available" >"$catalog"
  mv -f -- "$catalog" "$cache_dir/models"
  [ -z "$available" ] || printf '%s\n' "$available"
}

model_available() {
  [[ -n "$1" && "$1" != *$'\n'* ]] && grep -Fxq -- "$1" <<<"$2"
}

save_model() {
  mkdir -p -- "$cache_dir"
  printf '%s\n' "$model" >"$model_file"
}

select_model() {
  local available selected
  available=$(list_models)
  [ -n "$available" ] || die 'no available Codex models; check Codex authentication and configuration'
  if model_available "$model" "$available"; then
    return
  elif [ "$model_explicit" -eq 1 ]; then
    die "model '$model' is unavailable; run sysq models and use an exact model ID"
  elif [ -t 0 ] && [ -t 1 ]; then
    selected=$(gum filter --header 'Choose a Codex model' <<<"$available") || exit 0
    [ -n "$selected" ] || exit 0
    model_available "$selected" "$available" || die 'invalid model selection'
    model=$selected
    save_model
  else
    printf 'Available Codex models:\n%s\n' "$available" >&2
    die 'choose a model with sysq model, --model MODEL or SYSQ_MODEL'
  fi
}

thread_id() {
  jq -er '.threadId | strings | select(length > 0)' "$session_file" 2>/dev/null || printf 'none\n'
}

prepare_state_dir() {
  mkdir -p -- "$state_dir"
  chmod 700 -- "$state_dir"
}

case "$mode" in
  models)
    list_models
    exit 0
    ;;
  model)
    if [ "$#" -gt 0 ]; then
      [ "$#" -eq 1 ] && [ -n "$1" ] || die 'sysq model accepts one MODEL'
      model=${1#openai-codex/}
      model_explicit=1
    else
      model=""
      model_explicit=0
    fi
    select_model
    save_model
    printf 'Saved Codex model: %s\n' "$model"
    exit 0
    ;;
  doctor)
    printf 'codex: %s\n' "$(codex --version)"
    printf 'model: %s\n' "${model:-not selected (run sysq model)}"
    printf 'Thread ID: %s\n' "$(thread_id)"
    printf 'ui: gum %s\n' "$(gum --version)"
    printf '\nAvailable Codex models:\n'
    list_models
    exit 0
    ;;
esac

cleanup() {
  if [ -n "$tmpdir" ]; then
    rm -rf -- "$tmpdir"
  fi
}
cancel_backend() {
  trap '' HUP INT TERM
  if [ -n "$backend_pid" ]; then
    kill -s "$1" "$backend_pid" 2>/dev/null || :
    wait "$backend_pid" 2>/dev/null || :
  fi
  exit "$2"
}
trap cleanup EXIT
trap 'cancel_backend HUP 129' HUP
trap 'cancel_backend INT 130' INT
trap 'cancel_backend TERM 143' TERM

histdb_file="${HISTDB_FILE:-${HOME}/.histdb/zsh-history.db}"

redact() {
  sed -E \
    -e '/(token|password|passwd|secret|api[_-]?key|access[_-]?key|private[_-]?key|authorization|cookie|bearer|--user([=[:space:]]|$)|(curl|wget|httpie).*([[:space:]]-[ubH]|--header|--data)|[a-z]+:\/\/[^/[:space:]]+@)/I s/^[^\t]*/[sensitive command omitted]/'
}

sql_escape() {
  printf '%s' "$1" | sed "s/'/''/g"
}

history_context() {
  [ -r "$histdb_file" ] || return 0
  local where limit host directory
  case "$mode" in
    last|error)
      where=1
      if [[ -n "${HISTDB_SESSION:-}" ]]; then
        [[ "$HISTDB_SESSION" =~ ^[0-9]+$ ]] || return 0
        where+=" and h.session = $HISTDB_SESSION"
      fi
      limit=1
      ;;
    history)
      [[ "$question" == *[![:space:]]* ]] || return 0
      where="instr(lower(c.argv), lower('$(sql_escape "$question")')) > 0"
      limit=20
      ;;
    *) return 0 ;;
  esac
  host=$(sql_escape "${SYSQ_HISTORY_HOST:-$(uname -n)}")
  directory=$(sql_escape "$PWD")
  sqlite3 -readonly -separator $'\t' "$histdb_file" "
    select case when c.argv glob ('*[' || char(1) || '-' || char(31) || char(127) || ']*')
                then '[non-printable command omitted]' else c.argv end,
           p.dir, h.exit_status, h.session, datetime(h.start_time, 'unixepoch', 'localtime')
    from history h
    join commands c on c.id = h.command_id
    join places p on p.id = h.place_id
    where p.host = '$host' and p.dir = '$directory'
      and h.exit_status is not null and $where
      and ltrim(c.argv) not like 'sysq%' and ltrim(c.argv) not like 'command sysq%'
    order by h.id desc limit $limit;
  " | redact
}

show_context() {
  printf 'Model: %s\nOS: %s\nShell: %s\nCWD: %s\nDetail: %s\nWeb: %s\n' \
    "${model:-not selected (run sysq model)}" "$(uname -srm)" "${SHELL:-unknown}" "$PWD" "$verbosity" "$use_web"
  printf '\nThread ID: %s\n\nHistory context: none\n' "$(thread_id)"
}

prepare_request() {
  select_model
  prepare_state_dir
  tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/sysq.XXXXXXXX")
  prompt_file="$tmpdir/prompt"
  system_file="$tmpdir/system"
  result_file="$tmpdir/result.json"
  labels_file="$tmpdir/labels"
  {
    cat '@skillPrompt@'
    printf '\n\nReturn only a JSON object matching this schema, without Markdown fences or extra text:\n'
    cat '@responseSchema@'
    if [ "$use_web" -eq 0 ]; then
      printf '\nWeb access is disabled. Use only the supplied context and local read-only tools.\n'
    else
      printf '\nWeb search is enabled. Prefer primary sources when current information matters.\n'
    fi
  } >"$system_file"
}

write_prompt() {
  local history
  history=$(history_context)
  printf '## Runtime context\n\n'
  printf 'Operating system: %s\n' "$(uname -srm)"
  printf 'Shell: %s\n' "${SHELL:-unknown}"
  printf 'Working directory: %s\n' "$PWD"
  printf 'Mode: %s\n\n' "$mode"
  printf 'Answer detail: %s\n\n' "$verbosity"
  if [ -n "$history" ]; then
    printf 'Relevant history entries (command, cwd, exit status, session, time):\n%s\n\n' "$history"
  fi
  case "$mode" in
    explain)
      printf 'Explain this command. Do not execute it:\n\n%s\n' "$question"
      ;;
    last)
      printf 'Explain the last command, especially a non-zero exit status. User clarification: %s\n' "${question:-none}"
      ;;
    history)
      printf 'Use the supplied history matches to answer this request: %s\n' "$question"
      ;;
    fix)
      printf 'Diagnose and correct this command or error. Prefer the smallest safe change:\n\n%s\n' "$question"
      ;;
    safer)
      printf 'Rewrite this as a safer command. Prefer previews and dry-runs, and explain the risk removed:\n\n%s\n' "$question"
      ;;
    nix)
      printf 'Answer this Nix/NixOS question using the local flake and installed read-only tools when useful:\n\n%s\n' "$question"
      ;;
    error)
      printf 'Diagnose the last history command using its exit status and this pasted error text. Do not claim stderr was captured:\n\n%s\n' "${question:-no error text supplied}"
      ;;
    *)
      printf 'Question:\n\n%s\n' "$question"
      ;;
  esac
}

copy_command() {
  if [[ -n "${WAYLAND_DISPLAY:-}" ]] && printf '%s' "$1" | timeout 2 wl-copy >/dev/null 2>&1; then
    printf 'Copied to clipboard.\n' >&2
  elif [[ -n "${DISPLAY:-}" ]] && printf '%s' "$1" | timeout 2 xclip -selection clipboard -in >/dev/null 2>&1; then
    printf 'Copied to clipboard.\n' >&2
  elif [[ -n "${TMUX:-}" ]] && command -v tmux >/dev/null 2>&1 &&
      printf '%s' "$1" | timeout 2 tmux load-buffer -w - >/dev/null 2>&1; then
    printf 'Copied to tmux buffer (prefix ] to paste).\n' >&2
  else
    return 1
  fi
}

show_response() {
  local command_count selection match index selected_command risk
  jq -es '
    length == 1 and (.[0] |
      type == "object" and keys == ["answer", "commands", "needs_clarification"] and
      (.answer | type == "string") and
      (.needs_clarification | type == "boolean") and
      (.commands | type == "array" and all(.[];
        type == "object" and keys == ["command", "description", "risk"] and
        (.command | type == "string") and
        (.description | type == "string") and
        (.risk | . == "read-only" or . == "changes-files" or . == "destructive")
      ))
    )
  ' "$result_file" >/dev/null 2>&1 || die 'Codex returned a response that does not match the sysq schema'

  jq -r '.answer' "$result_file"
  command_count=$(jq '.commands | length' "$result_file")
  [ "$command_count" -gt 0 ] || return 0
  jq -r '.commands[] | "[\(.risk)] \(.command) — \(.description)" | gsub("\r"; "\\r") | gsub("\n"; "\\n")' "$result_file" >"$labels_file"

  printf '\n'
  if [ ! -t 0 ] || [ ! -t 1 ]; then
    cat "$labels_file"
    exit 0
  fi

  if [ "$interactive" -eq 1 ]; then
    selection=$(gum choose --header 'Select a command' --height 10 < <(cat "$labels_file"; printf '%s\n' 'Ask a follow-up' 'Close')) || exit 0
    case "$selection" in
      'Ask a follow-up') return 0 ;;
      Close) exit 0 ;;
    esac
  else
    selection=$(gum choose --header 'Select a command' --height 10 <"$labels_file") || exit 0
  fi

  [[ -n "$selection" && "$selection" != *$'\n'* ]] || exit 0
  match=$(grep -Fnxm1 -- "$selection" "$labels_file") || exit 0
  index=$((${match%%:*} - 1))
  selected_command=$(jq -r ".commands[$index].command" "$result_file")
  risk=$(jq -r ".commands[$index].risk" "$result_file")
  if [ "$risk" = "destructive" ]; then
    gum confirm 'This command is destructive. Insert it without running?' || exit 0
  fi

  if [ -n "$return_file" ]; then
    printf '%s' "$selected_command" >"$return_file"
    copy_command "$selected_command" || :
  else
    copy_command "$selected_command" || printf 'Clipboard unavailable. Enable sysq init zsh integration to fill the next shell prompt.\n' >&2
    printf '\n%s\n' "$selected_command"
  fi
  exit 0
}

ask() {
  local status
  if [ -z "$tmpdir" ]; then
    prepare_request
  fi
  write_prompt >"$prompt_file"
  set -- ask --session-file "$session_file" --model "$model" --prompt-file "$prompt_file" \
    --system-file "$system_file" --schema-file '@responseSchema@'
  if [ "$interactive" -eq 1 ]; then
    set -- "$@" --thread-id-file "$tmpdir/thread"
    if [ -s "$tmpdir/thread" ]; then
      set -- "$@" --expected-thread-id "$(<"$tmpdir/thread")"
    fi
  fi
  if [ "$use_web" -eq 1 ]; then
    set -- "$@" --web
  fi
  if [ -t 1 ]; then
    printf 'Codex · %s думает…  Ctrl-C — отменить\n\n' "$model" >&2
  fi
  (exec python3 '@codexClient@' "$@") </dev/null >"$result_file" &
  backend_pid=$!
  if wait "$backend_pid"; then
    backend_pid=""
  else
    status=$?
    backend_pid=""
    printf 'sysq: Codex request failed\n' >&2
    exit "$status"
  fi
  show_response
}

parse_slash_mode() {
  local slash=${question%% *}
  case "$slash" in
    /teach|/brief) verbosity=${slash#/} ;;
    /explain|/last|/history|/nix|/fix|/safer|/error) mode=${slash#/} ;;
    /refresh) ;;
    /context|/new)
      [ "$question" = "$slash" ] || return 0
      mode=${slash#/}
      ;;
    *) return 0 ;;
  esac
  question=${question#"$slash"}
  question=${question# }
}

question="$*"
if [ -t 0 ] && [ -t 1 ] && [ "$return_interactive" -eq 1 ]; then
  interactive=1
fi
if [ -z "$question" ]; then
  case "$mode" in
    last|context|new) ;;
    *)
      if [ ! -t 0 ]; then
        question=$(cat)
      else
        if [ -t 1 ]; then
          interactive=1
        fi
        if [ "$mode" = "explain" ]; then
          question=$(gum write --header 'Command to explain' --placeholder 'find . -type f -mtime +30 -delete')
        else
          question=$(gum write --header 'Ask Codex' --placeholder 'How do I find the process listening on port 8080?')
        fi
      fi
      ;;
  esac
fi

while :; do
  parse_slash_mode
  case "$mode" in
    context) show_context ;;
    new)
      prepare_state_dir
      backend reset --session-file "$session_file" </dev/null
      if [ -n "$tmpdir" ]; then
        rm -f -- "$tmpdir/thread"
      fi
      printf 'Started a new sysq session.\n'
      ;;
    last) ask ;;
    *)
      if [[ "$question" == *[![:space:]]* ]]; then
        ask
      else
        exit 0
      fi
      ;;
  esac
  [ "$interactive" -eq 1 ] || exit 0
  IFS= read -r -p $'\nFollow-up (Enter to close): ' question || exit 0
  [[ "$question" == *[![:space:]]* ]] || exit 0
  mode=ask
done
