from pathlib import Path
from datetime import datetime, timezone
from hashlib import sha256
import os
import subprocess
import tempfile
import sys

src = Path(sys.argv[1])
assert sha256(src.read_bytes()).hexdigest() == 'bc1a97fb6c3b4fef065227c6d1530ee580f0af3966d36a967fbca2da1c7000ac'
old = src.read_text()
begin = old.index('      ts=$$(find . -type f ')
end = old.index('\n', begin)
new = old[:begin] + '      ts=$(SOURCE_DATE_EPOCH); \\' + old[end:]
epoch = 1795911899

def version(t):
    return datetime.fromtimestamp(t, timezone.utc).strftime('0.%y%m%d.') + f'{t % 86400:05}'

with tempfile.TemporaryDirectory() as name:
    directory = Path(name)
    sample = directory / 'Makefile'
    sample.touch()
    po = directory / 'po'
    po.mkdir()
    (po / 'sample').touch()
    for t in (1798126796, 1798130495, 1798131276, 1798132540):
        os.utime(sample, (t, t))
        for source, expected in [(old, version(t)), (new, version(epoch))]:
            macro = source[source.index('define findrev'):source.index('endef', source.index('define findrev')) + 5]
            script = macro + '\nall:\n\t@echo $(strip $(call findrev,1)) $(strip $(call findrev))\n'
            out = subprocess.check_output(['make', '-sf', '-'], cwd=name, text=True, input=script, env=dict(os.environ, SOURCE_DATE_EPOCH=str(epoch), GIT_CEILING_DIRECTORIES=str(directory.parent))).split()
            assert out[0] == expected, out
            if source == new:
                assert out[1] == expected, out
        print(t, version(t), '->', version(epoch))
if len(sys.argv) > 2:
    with Path(sys.argv[2]).open('x') as out:
        out.write(new)
