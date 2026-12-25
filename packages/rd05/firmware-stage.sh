set -euo pipefail
umask 022
jobs=$NIX_BUILD_CORES
[[ $jobs =~ ^[1-9][0-9]*$ ]]
if ((jobs > 12)); then jobs=12; fi
echo "RD05: make -j$jobs"
[[ $(id -u) == 1000 && $(id -g) == 100 ]]
test ! -e /nix/store
test ! -e /source/fullflash-templates
test "$(awk -F: 'NR>2 {gsub(/ /,"",$1); print $1}' /proc/self/net/dev)" = lo
mkdir /work/home
cp -R /source /work/tree
cd /work/tree
chmod -R u+w .
touch -d "@$SOURCE_DATE_EPOCH" scripts/get_source_date_epoch.sh
test "$(scripts/get_source_date_epoch.sh "$PWD/package/base-files")" = "$SOURCE_DATE_EPOCH"
test "$(cat version.date)" = "$SOURCE_DATE_EPOCH"
run() {
  local log=/work/$1.log
  shift
  "$@" > "$log" 2>&1 || { tail -25 "$log"; exit 1; }
}
run feeds ./scripts/feeds update -a
cmp vendor/luci/luci.mk feeds/luci/luci.mk
run install ./scripts/feeds install luci liblzma libnetsnmp libev libpam libtirpc
run config make -j"$jobs" defconfig
if grep -Ei 'error:|recursive dependency|WARNING: Makefile|not found|failed to' /work/config.log; then exit 1; fi
cmp .config /tmp/check/config
test ! -e files
cp -R /tmp/lab files
chmod -R u+w files
diff -r /tmp/lab files
mkdir -p dl
cp /dl/* dl/
awk '{print $2 "  " $1}' /tmp/check/requests.list | (cd dl && sha256sum --quiet -c -)
if [[ $1 == prepare ]]; then
  sha256sum .config > /work/ready
  exit 0
fi
[[ $1 == world ]]
run download make -j"$jobs" download
run world make -j"$jobs" RTL8197F_FULLFLASH_ENABLED= RD05_FULLFLASH_IMAGE= world
cd /work/tree/bin/targets/realtek/rtl8197f
sha256sum -c sha256sums
cd /
python3 -I /tmp/check/verify-build.py
python3 -I /tmp/check/modules.py
bash /tmp/check/check-signature.sh /work/tree/staging_dir/host /work/tree/package/base-files/files/lib/upgrade/fwtool.sh
