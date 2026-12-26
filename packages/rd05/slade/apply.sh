set -eu
umask 077
export LC_ALL=C
: "${gateway:?}" "${mode:?}" "${admin_digest:?}" "${wireless:?}" "${dhcp:?}" "${firewall:?}"
[ "$(cat /tmp/sysinfo/board_name)" = xiaomi,r4-rd05 ]
[ "$(uci -q get 'system.@system[0].hostname')" = slade ]
[ "$(uci -q get network.lan.ipaddr)" = "$gateway" ]
[ "$(sha256sum /rom/etc/dropbear/authorized_keys | cut -d' ' -f1)" = "$admin_digest" ]
for pkg in ${packages:?}; do
  if [ ! -f "/rom/usr/lib/opkg/info/$pkg.control" ]; then
    echo "Missing ROM package $pkg; rebuild and upgrade Slade first." >&2
    exit 1
  fi
done
[ "$(uci show dropbear | grep -c '=dropbear$')" = 1 ]
[ "$(uci get dropbear.main)" = dropbear ]
[ "$(sha256sum /etc/dropbear/authorized_keys | cut -d' ' -f1)" = "$admin_digest" ]
for name in wireless dhcp firewall dropbear; do
  [ -f "/etc/config/$name" ] && [ ! -L "/etc/config/$name" ] || exit 1
  pending=$(uci changes "$name")
  [ -z "$pending" ]
done
command -v chpasswd >/dev/null
[ -f /etc/shadow ]
[ "$(uci show wireless | grep -c '=wifi-iface$')" = 2 ]
[ "$(uci show wireless | grep -c '=wifi-device$')" = 2 ]
for i in 0 1; do
  [ "$(uci -q get wireless.default_radio$i.device)" = "radio$i" ]
  [ "$(uci -q get wireless.default_radio$i.network)" = lan ]
  for field in radio$i.band default_radio$i.ifname default_radio$i.mode default_radio$i.encryption; do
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
restore=
service_action() { "/etc/init.d/$1" "$2"; }
reload_config() {
  case "$1" in
    wireless) wifi reload ;;
    firewall) fw4 check && fw4 reload ;;
    dhcp) service_action dnsmasq restart ;;
    dropbear) service_action dropbear reload ;;
  esac >/dev/null
}
cleanup() {
  trap - EXIT HUP INT TERM
  if [ -n "$restore" ]; then
    failed=0
    for name in $restore; do
      cp -p "$work/old-$name" /etc/config/.slade-restore &&
        mv -f /etc/config/.slade-restore "/etc/config/$name" &&
        reload_config "$name" || failed=1
    done
    if [ "$failed" = 1 ]; then
      echo RESTORE_FAILED
      exit 1
    fi
    echo ROLLED_BACK
  fi
  rm -f "$work"/old-* "$work/wireless" "$work/dhcp" "$work/firewall" "$work/dropbear" "$work/delta/"* /etc/config/.slade-new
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
stage() { uci -q -c "$work" -t "$work/delta" "$@"; }
printf '%s' "$wireless" > "$work/wireless"
printf '%s' "$dhcp" > "$work/dhcp"
printf '%s' "$firewall" > "$work/firewall"
cp /etc/config/dropbear "$work/dropbear"
for field in PasswordAuth RootPasswordAuth; do
  stage set "dropbear.main.$field=${password_auth:?}"
done
stage commit dropbear
for name in wireless dhcp firewall dropbear; do
  cp -p "/etc/config/$name" "$work/old-$name"
  stage export "$name" >/dev/null
done
[ "$(stage get firewall.outside.input)" = DROP ]
[ "$(stage get firewall.outside.forward)" = DROP ]
[ "$(stage get firewall.policy.forward)" = DROP ]
[ "$(stage get firewall.inside.input)" = ACCEPT ]
[ "$(stage get dhcp.router.ip)" = "$gateway" ]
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
if [ "${wired:-0}" != 1 ] && ! cmp -s "$work/wireless" "$work/old-wireless"; then
  echo 'Wireless settings differ. Connect Gru directly to Slade over eno2. No settings applied.' >&2
  exit 1
fi
for name in firewall dhcp wireless dropbear; do
  pending=$(uci changes "$name")
  [ -z "$pending" ]
  cmp -s "/etc/config/$name" "$work/old-$name"
  if ! cmp -s "$work/$name" "/etc/config/$name"; then
    cp "$work/$name" /etc/config/.slade-new
    chmod 600 /etc/config/.slade-new
    restore="$name $restore"
    mv -f /etc/config/.slade-new "/etc/config/$name"
    reload_config "$name"
  fi
done
ready() {
  service_action dnsmasq running >/dev/null || return 1
  service_action dropbear running >/dev/null || return 1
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
IFS= read -r -t 200 response
[ "$response" = CONFIRM ]
ready
if [ "$change_hash" = 1 ]; then
  cmp -s /etc/shadow "$work/original"
  cp -p "$work/etc/shadow" /etc/.slade-shadow
  mv -f /etc/.slade-shadow /etc/shadow
fi
restore=
printf 'CONFIRMED\n'
