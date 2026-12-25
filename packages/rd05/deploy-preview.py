import json
from pathlib import Path
import subprocess
import sys
import tempfile


lab, example = (Path(arg) / 'etc/config' for arg in sys.argv[1:])


def get(root, key):
    return subprocess.check_output(['uci', '-c', root, '-t', state, 'get', key], text=True).rstrip('\n')


def change(config, section, options, create=None):
    values = {}
    for name in options:
        field = f'{config}.{section}.{name}'
        value = get(example, field)
        if config == 'wireless' or get(lab, field) != value:
            values[name] = value
    if not values:
        return
    params = {'config': config, 'values': values}
    if create:
        params.update(type=create, name=section)
    else:
        params['section'] = section
    changes.append({'method': 'add' if create else 'set', 'params': params})


changes = []
with tempfile.TemporaryDirectory() as state:
    if (lab / 'firewall').read_bytes() != (example / 'firewall').read_bytes():
        raise ValueError('firewall changes require separate review')
    for key in ['network.br_lan.ports', 'network.wan.device', 'network.wan.proto', 'network.lan.device']:
        if get(lab, key) != get(example, key):
            raise ValueError(f'unsupported change: {key}')
    change('network', 'lan', ['ipaddr', 'netmask'])
    change('dhcp', 'lan', ['start', 'limit', 'leasetime', 'dhcpv4'])
    for index in range(2):
        device = f'radio{index}'
        iface = 'default_' + device
        if get(example, f'wireless.{device}.disabled') != '1' or get(example, f'wireless.{iface}.disabled') != '1':
            raise ValueError('refusing to enable a radio')
        change('wireless', device, ['serialize', 'country', 'channel', 'htmode', 'disabled'])
        change('wireless', iface, ['device', 'ifname', 'mode', 'network', 'ssid', 'encryption', 'disabled'], 'wifi-iface')
    print(json.dumps({
        'board': 'xiaomi,r4-rd05',
        'source': 'rd05-lab',
        'target': 'rd05-home-example',
        'changes': changes,
        'apply': {'rollback': True, 'timeout': 120},
        'reconnect': get(example, 'network.lan.ipaddr'),
    }, indent=2))
