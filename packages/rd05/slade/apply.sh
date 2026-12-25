set -eu
umask 077
export LC_ALL=C
: "${gateway:?}" "${mode:?}" "${admin_digest:?}" "${wireless_digest:?}"
[ "$(cat /tmp/sysinfo/board_name)" = xiaomi,r4-rd05 ]
[ "$(uci -q get 'system.@system[0].hostname')" = slade ]
[ "$(uci -q get network.lan.ipaddr)" = "$gateway" ]
[ "$(sha256sum /rom/etc/dropbear/authorized_keys | cut -d' ' -f1)" = "$admin_digest" ]
[ "$(sha256sum /rom/etc/config/wireless | cut -d' ' -f1)" = "$wireless_digest" ]
command -v chpasswd >/dev/null
[ -f /etc/shadow ] && [ -f /etc/config/wireless ] || exit 1
[ -z "$(uci changes wireless)" ]
[ "$(uci show wireless | grep -c '=wifi-iface$')" = 2 ]
[ "$(uci show wireless | grep -c '=wifi-device$')" = 2 ]
for i in 0 1; do
  [ "$(uci -q get wireless.default_radio$i.device)" = "radio$i" ]
  [ "$(uci -q get wireless.default_radio$i.network)" = lan ]
  for field in radio$i.band radio$i.channel radio$i.country radio$i.htmode default_radio$i.ifname default_radio$i.ssid default_radio$i.mode default_radio$i.encryption; do
    expected=$(uci -q -c /rom/etc/config get "wireless.$field")
    [ "$(uci -q get "wireless.$field")" = "$expected" ]
  done
done
printf 'READY\n'
[ "$mode" = apply ] || exit 0
IFS= read -r -t 180 psk
IFS= read -r -t 10 hash
[ "${#psk}" -ge 8 ] && [ "${#psk}" -le 63 ] || exit 1
printf '%s\n' "$hash" | grep -Eq '^[$]6[$][./A-Za-z0-9]{1,16}[$][./A-Za-z0-9]{86}$'
work=/tmp/slade-apply
mkdir "$work"
restore=0
cleanup() {
  trap - EXIT HUP INT TERM
  if [ "$restore" = 1 ]; then
    if ! cp -p "$work/previous" /etc/config/.slade-restore || ! mv -f /etc/config/.slade-restore /etc/config/wireless || ! wifi reload >/dev/null; then
      echo RESTORE_FAILED
      exit 1
    fi
    echo ROLLED_BACK
  fi
  rm -f "$work/previous" "$work/wireless" "$work/delta/wireless" /etc/config/.slade-new
  rm -f "$work/original" /etc/.slade-shadow "$work/etc/"* "$work/etc/.pwd.lock"
  rmdir "$work/delta" "$work/etc" "$work" 2>/dev/null || :
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
mkdir "$work/delta" "$work/etc"
valid_hash() {
  printf '%s\n' "$hash" | awk -F: 'NR==1 {h=$0;next} $1=="root" && $2==h {ok=1} END{exit !ok}' - "$1"
}
change_hash=0
if ! valid_hash /etc/shadow; then
  cp -p /etc/shadow "$work/original"
  cp -p /etc/passwd /etc/shadow "$work/etc/"
  printf 'root:%s\n' "$hash" | chpasswd -R "$work" -e
  valid_hash "$work/etc/shadow"
  change_hash=1
fi
cp -p /etc/config/wireless "$work/previous"
cp "$work/previous" "$work/wireless"
chmod 600 "$work/wireless"
stage() { uci -q -c "$work" -t "$work/delta" "$@"; }
for i in 0 1; do
  {
    printf "set wireless.default_radio%s.key='" "$i"
    printf '%s' "$(printf '%s\n' "$psk" | sed "s/'/'\\\\''/g")"
    printf "'\nset wireless.default_radio%s.disabled='0'\nset wireless.radio%s.disabled='0'\n" "$i" "$i"
  } | stage batch >/dev/null
done
stage commit wireless
for i in 0 1; do
  [ "$(stage get wireless.default_radio$i.key)" = "$psk" ]
  [ "$(stage get wireless.default_radio$i.disabled)$(stage get wireless.radio$i.disabled)" = 00 ]
done
[ -z "$(uci changes wireless)" ]
cmp -s /etc/config/wireless "$work/previous"
if ! cmp -s "$work/wireless" /etc/config/wireless; then
  cp "$work/wireless" /etc/config/.slade-new
  chmod 600 /etc/config/.slade-new
  restore=1
  mv -f /etc/config/.slade-new /etc/config/wireless
  wifi reload >/dev/null
fi
ready() {
  for i in 0 1; do
    [ "$(ubus call network.wireless status | jsonfilter -e "@.radio$i.up")" = true ] || return 1
    [ -d "/sys/class/net/wlan$i" ] || return 1
  done
}
tries=0
until ready; do
  tries=$((tries+1))
  [ "$tries" -lt 45 ] || exit 1
  sleep 1
done
printf 'RADIOS_UP\n'
IFS= read -r -t 45 response
[ "$response" = CONFIRM ]
ready
if [ "$change_hash" = 1 ]; then
  cmp -s /etc/shadow "$work/original"
  cp -p "$work/etc/shadow" /etc/.slade-shadow
  mv -f /etc/.slade-shadow /etc/shadow
fi
restore=0
printf 'CONFIRMED\n'
