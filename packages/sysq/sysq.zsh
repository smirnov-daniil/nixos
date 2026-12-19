_sysq_command() {
  HISTDB_FILE="${HISTDB_FILE:-}" HISTDB_SESSION="${HISTDB_SESSION:-}" SYSQ_HISTORY_HOST="$HOST" \
    command "${_sysq_executable:-sysq}" "$@"
}

sysq() {
  emulate -L zsh
  if [[ ! -o interactive || ! -t 0 || ! -t 1 || -n "${SYSQ_COMMAND_FILE:-}" ]]; then
    _sysq_command "$@"
    return $?
  fi

  local result_file exit_code=0
  result_file=$(mktemp "${TMPDIR:-/tmp}/sysq-result.XXXXXXXX") || return 1
  {
    SYSQ_COMMAND_FILE=$result_file _sysq_command "$@" || exit_code=$?
    if (( exit_code == 0 )) && [[ -s "$result_file" ]]; then
      print -z -- "$(<"$result_file")"
    fi
  } always {
    command rm -f -- "$result_file"
  }
  return $exit_code
}

_sysq_run() {
  local explain=${1:-0}
  local result_file
  result_file=$(mktemp "${TMPDIR:-/tmp}/sysq-result.XXXXXXXX") || return 1

  if [[ -n "${TMUX:-}" ]] && (( $+commands[tmux] )); then
    local popup_command executable=${_sysq_executable:-sysq}
    if (( explain )); then
      popup_command="${(q)executable} explain --return-file ${(q)result_file} -- ${(q)BUFFER}"
    else
      popup_command="${(q)executable} --return-file ${(q)result_file}"
    fi
    tmux display-popup -E -w '80%' -h '65%' -d "$PWD" \
      -e "HISTDB_FILE=${HISTDB_FILE:-}" -e "HISTDB_SESSION=${HISTDB_SESSION:-}" \
      -e "SYSQ_HISTORY_HOST=$HOST" "$popup_command"
  elif (( explain )); then
    _sysq_command explain --return-file "$result_file" -- "$BUFFER" </dev/tty >/dev/tty
  else
    _sysq_command --return-file "$result_file" </dev/tty >/dev/tty
  fi
  local exit_code=$?

  if (( exit_code == 0 )) && [[ -s "$result_file" ]]; then
    BUFFER=$(<"$result_file")
    CURSOR=${#BUFFER}
  fi

  rm -f -- "$result_file"
  zle reset-prompt
  return $exit_code
}

_sysq_question_mark() {
  if [[ -n "$BUFFER" ]]; then
    LBUFFER+='?'
    return
  fi

  zle -I
  _sysq_run 0
}

_sysq_explain_buffer() {
  [[ -n "$BUFFER" ]] || return 0
  zle -I
  _sysq_run 1
}

zle -N _sysq_question_mark
zle -N _sysq_explain_buffer

bindkey '?' _sysq_question_mark
bindkey '^[?' _sysq_explain_buffer
