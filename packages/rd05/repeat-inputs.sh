set -euo pipefail
[[ $SOURCE_DATE_EPOCH == 1795911899 ]]
echo 'ea9e4d54d184d3b6d0dab431b34a5298d0890f1acc159cb664f83919a8772c56  package/base-files/Makefile' | sha256sum -c -
echo 'bc1a97fb6c3b4fef065227c6d1530ee580f0af3966d36a967fbca2da1c7000ac  vendor/luci/luci.mk' | sha256sum -c -
printf '%s  %s\n' 3927d6d62eb1b7825c91c151bebf861f51e5cc6841e6ab01eacf1b4d8c5dd6a6 "$1" | sha256sum -c -
cp "$1" vendor/luci/luci.mk
python3 -I - <<'PY'
from pathlib import Path
path = Path('package/base-files/Makefile')
source = path.read_text()
line = '\t$(Package/base-files/install-key)\n'
assert source.count(line) == 1
assert '$(STAGING_DIR_HOST)/bin/usign -G' in source
path.write_text(source.replace(line, ''))
PY
