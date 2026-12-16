set -euo pipefail
umask 077
state=/var/lib/sanctum-media
media=/srv/media
old_client=/srv/qbittorrent/qBittorrent
seerr=/var/lib/private/jellyseerr/config
apps=(sonarr radarr lidarr prowlarr bazarr jellyfin seerr)
units=(qbittorrent.service "${apps[@]/%/.service}")
setup=nixflix-setup-dirs.service

fail() {
  printf '%s\n' "$1" >&2
  exit 1
}

check_mount() {
  [[ $(findmnt -rn -o FSTYPE,FSROOT -M "$1") == "btrfs /$2" ]] || fail "Unexpected mount: $1"
}

check_empty() {
  [[ $(realpath -e "$state") == "$state" && $(stat -c %u:%g:%a "$state") == 0:0:711 ]] || fail 'Unsafe state directory'
  [[ $(findmnt -rn -o TARGET -T "$state") == / ]] || fail 'Expected state on the root filesystem'
  [[ -z $(find "$state" -mindepth 1 ! -type d -printf x -quit) ]] || fail 'Destination is not empty; refusing to replace it'
}

check_stopped() {
  local unit
  for unit in "$setup" "${units[@]}"; do
    [[ $(systemctl show -p ActiveState --value "$unit") == inactive ]] || fail "Not stopped: $unit"
  done
}

check_dirs() {
  local path rootid
  check_mount "$media" media
  check_mount /srv/qbittorrent qbittorrent
  rootid=$(btrfs inspect-internal rootid "$media")
  for path in "$media"/{movies,music,tv}; do
    [[ -d $path && $(realpath -e "$path") == "$path" && $(findmnt -rn -o TARGET -T "$path") == "$media" && $(btrfs inspect-internal rootid "$path") == "$rootid" ]] || fail "Unexpected library: $path"
  done
  [[ ! -e $media/downloads && ! -L $media/downloads ]] || fail 'Existing downloads directory; inspect it first'
  for path in sonarr radarr prowlarr jellyfin bazarr; do
    check_mount "/srv/$path" "$path"
  done
  for path in /srv/lidarr "$seerr"; do
    [[ $(realpath -e "$path") == "$path" && $(findmnt -rn -o TARGET -T "$path") == / ]] || fail "Expected original SSD state: $path"
  done
}

copy_app() {
  local name=$1 source=$2 db=$3 settings=$4 target="$stage/$1" result file
  local -a flags=(-aHAXx --numeric-ids)
  for file in "$source/$db" "$source/$settings"; do
    [[ -s $file && -f $file && $(realpath -e "$file") == "$file" ]] || fail "Missing or unsafe: $file"
  done
  if [[ $settings == config.xml ]]; then
    awk '/<ApiKey>[[:alnum:]-]+<\/ApiKey>/ { found++ } END { exit found != 1 }' "$source/$settings" || fail "Missing or ambiguous local API key: $name"
  fi
  [[ -z $(find "$source" -xdev ! -type d ! -type f ! -type l -printf x -quit) ]] || fail "Inspect special files in $name before migrating"
  if [[ $name == prowlarr || $name == seerr ]]; then
    [[ $(stat -c %u:%g "$source/$db") == 65534:65534 ]] || fail "Unexpected original owner: $name"
    flags+=(--usermap="65534:$(id -u "$name")" --groupmap="65534:$(id -g "$name")")
  fi
  printf 'Preparing %s\n' "$name"
  mkdir "$target"
  rsync "${flags[@]}" "$source/" "$target/"
  result=$(rsync "${flags[@]}" --dry-run --checksum --itemize-changes --out-format='%i' "$source/" "$target/")
  [[ -z $result ]] || fail "Source changed or verification failed: $name"
  find "$target" -type l -print0 | while IFS= read -r -d '' file; do
    [[ $(readlink "$file") != /* && $(realpath -m "$file") == "$target/"* ]] || fail "External link in $name; inspect the staging copy"
  done
  [[ $(stat -c %u "$target/$db") == "$(id -u "$name")" ]] || fail "Wrong database owner: $name"
  chown "$name:$(id -g "$name")" "$target"
  chmod 0700 "$target"
  [[ $(sqlite3 -readonly "$target/$db" 'PRAGMA integrity_check;') == ok ]] || fail "SQLite check failed: $name"
}

prepare() {
  check_stopped
  check_dirs
  if [[ ! -e $state && ! -L $state ]]; then
    mkdir -m 0711 "$state"
  fi
  check_empty
  [[ $(getent group media | cut -d: -f3) == 987 ]] || fail 'Unexpected media group'
  stage=$(mktemp -d /var/lib/.sanctum-stage.XXXXXXXX)
  printf 'Private staging directory: %s\n' "$stage"
  copy_app sonarr /srv/sonarr sonarr.db config.xml
  copy_app radarr /srv/radarr radarr.db config.xml
  copy_app lidarr /srv/lidarr lidarr.db config.xml
  copy_app prowlarr /srv/prowlarr prowlarr.db config.xml
  copy_app bazarr /srv/bazarr db/bazarr.db config/config.yaml
  copy_app jellyfin /srv/jellyfin data/data/jellyfin.db config/system.xml
  copy_app seerr "$seerr" db/db.sqlite3 settings.json
  local ini="$old_client/config/qBittorrent.conf"
  [[ -f $ini && $(realpath -e "$ini") == "$ini" ]] || fail 'Missing original client configuration'
  awk '
    /^\[/ { section = $0; next }
    section == "[WebUI]" || (section == "[Preferences]" && /^WebUI\\/) {
      if (section == "[Preferences]") sub(/^WebUI\\/, "")
      if (/^Username=/) {
        if (!/^Username=[[:alnum:]_.-]+$/) exit 1
        user++; print "WebUI\\" $0
      }
      if (/^Password_PBKDF2=/) {
        sub(/^Password_PBKDF2=/, "")
        if (/^".*"$/) { sub(/^"/, ""); sub(/"$/, "") }
        if (!/^@ByteArray\([A-Za-z0-9+\/]+=*:[A-Za-z0-9+\/]+=*\)$/) exit 1
        hash++; print "WebUI\\Password_PBKDF2=" $0
      }
    }
    END { if (user != 1 || hash != 1) exit 1 }
  ' "$ini" > "$stage/.qbittorrent-webui" || fail 'Expected a single WebUI user and PBKDF2 hash; inspect privately'
  chmod 0400 "$stage/.qbittorrent-webui"
  check_stopped
  check_empty
  check_dirs
  mkdir "$media/downloads"
  chown root:media "$media/downloads"
  chmod 2770 "$media/downloads"
  install -d -o root -g media -m 2770 "$media/downloads/torrent" "$media/downloads/torrent"/{movies,music,tv,prowlarr,temp,default}
  chmod 0711 "$stage"
  mv --exchange --no-copy -T "$stage" "$state"
  printf 'Prepared. Services are stopped. Inspect the new state before running tai-lung-media start.\n'
}

all_active() {
  local unit
  for unit in "${units[@]}"; do
    systemctl is-active --quiet "$unit" || return 1
  done
}

start() {
  [[ -s $state/.qbittorrent-webui && ! -e $state/.fresh-approved ]] || fail 'Prepare the restored state first'
  check_stopped
  trap stop EXIT
  trap 'exit 1' HUP INT TERM
  for marker in .restore-verified .download-policy-verified .enabled; do
    install -m 0600 /dev/null "$state/$marker"
  done
  if ! systemctl start "$setup" || ! systemctl start "${units[@]}" || ! all_active; then
    fail 'Media startup failed; revoking automatic startup'
  fi
  trap - EXIT HUP INT TERM
  printf 'Media stack started. Verify login, libraries and history.\n'
}

stop() {
  rm -f -- "$state/.enabled"
  systemctl stop "${units[@]}" "$setup"
}

[[ $EUID == 0 ]] || fail 'Run as root'
exec 9>/run/tai-lung-media.lock
flock -n 9 || fail 'Another media transition is running'
case "$*" in
  prepare)
    [[ $MEDIA_REVIEW == true ]] || fail 'Preparation requires the read-only review configuration'
    prepare
    ;;
  start) start ;;
  stop) stop ;;
  *) fail 'Usage: tai-lung-media prepare|start|stop' ;;
esac
