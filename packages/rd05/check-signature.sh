set -euo pipefail
umask 077
work=$(mktemp -d /tmp/rd05-test.XXXXXX)
trap 'rm -f "$work"/*; rmdir "$work"' EXIT
export PATH="$1/bin:$PATH" LD_LIBRARY_PATH="$1/lib"
sed -e "s|/rom/etc/rd05/firmware.pub|$work/trusted.pub|g" -e "s|/usr/bin/ucert|$1/bin/ucert|g" "$2" > "$work/policy"
cd "$work"
printf '\nfwtool_check_signature "$@"\n' >> policy
reject() {
  if bash policy "$1" >/dev/null 2>&1; then
    echo "Unexpected signature acceptance: $2" >&2
    exit 1
  fi
  echo "Rejected: $2"
}
printf 'RD05 firmware test\n' > unsigned
usign -G -s temporary -p signer.pub
ucert -I -c test.ucert -p signer.pub -s temporary
usign -S -m unsigned -s temporary -x test.sig
before=$(stat -c %s test.ucert)
ucert -A -c test.ucert -x test.sig || test "$?" -eq 1
[[ $(stat -c %s test.ucert) -gt $before ]]
ucert -V -m unsigned -c test.ucert -p signer.pub
cp unsigned signed
fwtool -S test.ucert signed
reject signed unprovisioned
usign -G -s other -p trusted.pub
reject signed foreign
cp signer.pub trusted.pub
bash policy signed
echo 'Accepted: trusted signature'
reject unsigned unsigned
printf 'X' | dd of=signed bs=1 count=1 conv=notrunc status=none
reject signed modified
