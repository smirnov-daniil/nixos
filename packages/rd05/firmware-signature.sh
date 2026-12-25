fwtool_check_signature() (
	set -o pipefail
	key=/rom/etc/rd05/firmware.pub
	[ "$#" -eq 1 ] && [ -s "$key" ] && [ -x /usr/bin/ucert ] || {
		echo 'RD05 firmware trust is not provisioned' >&2
		exit 1
	}
	cert=$(mktemp /tmp/rd05-signature.XXXXXX) || exit 1
	trap 'rm -f "$cert"' EXIT
	fwtool -q -s "$cert" "$1" && [ -s "$cert" ] || exit 1
	fwtool -q -T -s /dev/null "$1" | /usr/bin/ucert -V -m - -c "$cert" -p "$key"
)

