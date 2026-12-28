# Keep the wrapper's standard completions when a project modifies PATH in place.
typeset -ga _flake_base_fpath
_flake_base_fpath=($fpath)

_flake_project_completions() {
  local key=$PATH
  [[ $PATH == /* && $PATH != *:[^/]* && $PATH != *: ]] || key="$PWD:$PATH"
  [[ ${_flake_completion_path-} == "$key" ]] && return
  _flake_completion_path=$key
  if [[ ${_comps[codex]} == _codex ]]; then
    unfunction _codex 2>/dev/null
    autoload -Uz _codex
  fi
  local bin directory file
  local -aU directories
  for bin in $path; do
    if [[ $bin == $_flake_bundle_marker ]]; then
      directories+=($_flake_bundle_fpath)
      continue
    fi
    for directory in "$bin/../share/zsh/site-functions" "$bin/../share/zsh/vendor-completions"; do
      for file in "$directory"/_*(N); do
        if (( ${directories[(Ie)$_flake_bundle_fpath[1]]} && ${_flake_bundle_sources[(Ie)${file:A}]} )); then
          continue
        fi
        directories+=(${directory:A})
        break
      done
    done
  done
  local -aU next=($directories $_flake_base_fpath)
  [[ ${(j.:.)next} == ${(j.:.)fpath} ]] && return
  typeset -ga _flake_project_files
  local -aU files stale previous
  previous=(${_flake_project_files:t})
  local fn
  for directory in $directories; do
    (( ${_flake_bundle_fpath[(Ie)$directory]} )) || files+=("$directory"/_*(N))
  done
  stale=(${_flake_project_files:t} ${files:t})
  for fn in ${(k)functions_source}; do
    (( ${_flake_project_files[(Ie)${functions_source[$fn]}]} )) && stale+=($fn)
  done
  (( $#stale )) && unfunction -- $stale 2>/dev/null
  _flake_project_files=($files)
  fpath=($next)
  local -A overrides services
  local cmd original
  for cmd in ${(k)_comps}; do
    fn=${_comps[$cmd]}
    original=${_flake_auto_comps[$cmd]}
    [[ $fn == $original ]] && continue
    if (( ${previous[(Ie)$original]} )) && [[ -n ${functions_source[$fn]} || ${functions[$fn]} == *'autoload -X'* || -z ${functions[$fn]} ]]; then
      continue
    fi
    if (( $+_services[$cmd] )); then
      services[$cmd]=${_services[$cmd]}
    elif (( ! ${stale[(Ie)$fn]} )); then
      overrides[$cmd]=$fn
    fi
  done
  _comps=() _services=() _patcomps=() _postpatcomps=() _compautos=()
  _flake_compinit
  local -a matches
  for file in $files; do
    (( ${_flake_bundle_sources[(Ie)${file:A}]} )) || continue
    fn=${file:t}
    matches=($^fpath/$fn(N))
    [[ $matches[1] -ef $file && -f $_flake_bundle_fpath[1]/$fn ]] || continue
    unfunction "$fn" 2>/dev/null
    autoload -Uz "$_flake_bundle_fpath[1]/$fn"
  done
  _comps+=("${(@kv)overrides}")
  for cmd in ${(k)services}; do
    (( $+_comps[${services[$cmd]}] )) && compdef "$cmd=${services[$cmd]}"
  done
}
