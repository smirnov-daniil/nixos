import ipaddress
import json
import os
from contextlib import contextmanager, ExitStack
from pathlib import Path
import socket
import struct
import sys
import subprocess
import time


def run(*args, **kwargs):
    return subprocess.check_output(args, text=True, timeout=10, **kwargs).strip()


def ip(*args):
    run('ip', *args)


def uci(key):
    return run('uci', 'get', key)


@contextmanager
def network(fd):
    os.setns(fd, os.CLONE_NEWNET)
    try:
        yield
    finally:
        os.setns(router, os.CLONE_NEWNET)


def peer(port):
    ip('link', 'add', port, 'type', 'veth', 'peer', 'name', 'edge')
    os.unshare(os.CLONE_NEWNET)
    fd = os.open('/proc/self/ns/net', os.O_RDONLY)
    os.setns(router, os.CLONE_NEWNET)
    ip('link', 'set', 'edge', 'netns', f'/proc/{os.getpid()}/fd/{fd}')
    ip('link', 'set', port, 'up')
    with network(fd):
        ip('link', 'set', 'lo', 'up')
        ip('link', 'set', 'edge', 'up')
    return fd


def dnsmasq(stack, name, device, start, end, lease, *options):
    proc = stack.enter_context(subprocess.Popen([
        'dnsmasq', '--no-daemon', '--user=root', '--group=root', '--conf-file=/dev/null',
        '--no-hosts', '--no-resolv', '--bind-interfaces', '--interface=' + device,
        f'--dhcp-range={start},{end},255.255.255.0,{lease}', '--no-ping',
        f'--dhcp-leasefile=/tmp/{name}.leases', *options]))
    stack.callback(proc.terminate)
    deadline = time.monotonic() + 4
    while ':0043 ' not in Path('/proc/net/udp').read_text():
        if proc.poll() is not None or time.monotonic() > deadline:
            raise RuntimeError(f'{name} DHCP server not ready')
        time.sleep(0.05)


def dhcp(device, server, *, force_broadcast=False):
    mac = bytes.fromhex(json.loads(run('ip', '-j', 'link', 'show', device))[0]['address'].replace(':', ''))
    xid = os.urandom(4)
    header = struct.pack('!BBBB4sHH16x16s192x4s', 1, 1, 6, 0, xid, 0, 0 if force_broadcast else 0x8000, mac, bytes.fromhex('63825363'))
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_BINDTODEVICE, device.encode() + b'\0')
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
        sock.bind(('', 68))
        with socket.socket(socket.AF_PACKET, socket.SOCK_DGRAM, socket.htons(0x0800)) as incoming:
            incoming.bind((device, 0x0800))
            incoming.settimeout(4)
            return exchange(sock, incoming, xid, mac, header, server, device)


def exchange(sock, incoming, xid, mac, header, server, device):
    for kind in (1, 3):
        options = bytes([53, 1, kind, 55, 4, 1, 3, 6, 51])
        if kind == 3:
            options += bytes([50, 4]) + offer + bytes([54, 4]) + socket.inet_aton(server)
        sock.sendto((header + options + b'\xff').ljust(300, b'\0'), ('255.255.255.255', 67))
        while True:
            packet = incoming.recv(2048)
            offset = (packet[0] & 15) * 4
            if packet[9] == 17 and packet[offset:offset+4] == struct.pack('!HH', 67, 68):
                reply = packet[offset+8:]
                assert packet[12:16] == socket.inet_aton(server)
                assert reply[4:8] == xid and reply[28:34] == mac
                if header[10:12] == b'\0\0':
                    assert packet[16:20] == b'\xff' * 4
                break
        attrs = {}
        pos = 240
        while reply[pos] != 255:
            if not reply[pos]:
                pos += 1
                continue
            key, length = reply[pos:pos+2]
            attrs[key] = reply[pos+2:pos+2+length]
            pos += 2 + length
        assert attrs[53] == bytes([2 if kind == 1 else 5])
        if kind == 1:
            offer = reply[16:20]
        else:
            assert reply[16:20] == offer
    assert attrs[1] == socket.inet_aton('255.255.255.0')
    assert attrs[3] == attrs[6] == attrs[54] == socket.inet_aton(server)
    address = socket.inet_ntoa(offer)
    ip('addr', 'add', address + '/24', 'dev', device)
    ip('route', 'add', 'default', 'via', server)
    print(f'{device}: DHCP {address}, gateway and DNS {server}', flush=True)
    return address, int.from_bytes(attrs[51], 'big')


def reservations(plan):
    domain = uci('dhcp.resolver.domain')
    assert domain == 'lan' and plan['gateway'] == lan and plan['cidr'] == str(subnet)
    assert ipaddress.ip_address(plan['spare']) < first
    sections = [line.split('=')[0] for line in run('uci', 'show', 'dhcp').splitlines() if line.endswith('=host')]
    assert len(sections) == len(plan['hosts'])
    options = ['--domain=' + domain, '--dhcp-broadcast=tag:needs-broadcast']
    names = set()
    router_name = uci('dhcp.router.name')
    assert router_name == plan['hostname'] + '.' + domain and uci('dhcp.router.ip') == lan
    records = [f'{lan} {router_name}\n']
    overrides = {}
    for line in run('uci', 'show', 'dhcp').splitlines():
        if line.endswith('=domain') and line != 'dhcp.router=domain':
            section = line.split('=')[0]
            fqdn = uci(section + '.name')
            address = uci(section + '.ip')
            assert fqdn not in overrides
            overrides[fqdn] = address
            records.append(f'{address} {fqdn}\n')
    for name in ('jellyfin', 'home', 'updaterr', 'terminal'):
        assert overrides[f'{name}.ssmirnovd.online'] == plan['hosts']['tai-lung']['ip']
    for section in sections:
        name = uci(section + '.name')
        names.add(name)
        host = plan['hosts'][name]
        assert uci(section + '.mac') == host['mac'] and uci(section + '.ip') == host['ip']
        assert uci(section + '.dns') == '1'
        assert uci(section + '.broadcast') == str(int(host['broadcast']))
        tag = ',set:needs-broadcast' if host['broadcast'] else ''
        options.append(f"--dhcp-host={host['mac']}{tag},{host['ip']},{name}")
        records.append(f"{host['ip']} {name}.{domain}\n")
    assert names == set(plan['hosts'])
    Path('/tmp/static.hosts').write_text(''.join(records))
    return options + ['--addn-hosts=/tmp/static.hosts'], overrides


def check_reservations(hosts):
    clients = {}
    for index, (name, host) in enumerate(hosts.items()):
        port = f'client{index}'
        fd = peer(port)
        ip('link', 'set', port, 'master', bridge)
        with network(fd):
            ip('link', 'set', 'edge', 'address', host['mac'])
            assigned, _ = dhcp('edge', lan, force_broadcast=host['broadcast'])
            assert assigned == host['ip']
            clients[name] = fd
            print(f'{name}.lan: reserved DHCP address verified', flush=True)
    return clients


def check_forwards(stack, client_fd, target):
    redirects = [line.split('=')[0] for line in run('uci', 'show', 'firewall').splitlines() if line.endswith('=redirect')]
    assert len(redirects) == 2
    assert all(uci(section + '.proto') == 'tcp' and uci(section + '.family') == 'ipv4' for section in redirects)
    with network(client_fd):
        web = [listen(stack, target, port) for port in (80, 443)]
        ssh = listen(stack, target, 22)
    with network(provider):
        for service in web:
            connect(service, upstream, wan)
            blocked(service)
        blocked(ssh, wan)
        blocked(ssh)
    print(f'WAN TCP 80/443 forwarded to {target}; TCP 22 and direct WAN-to-LAN access timed out', flush=True)


def listen(stack, address, port=0):
    sock = stack.enter_context(socket.socket())
    sock.settimeout(3)
    sock.bind((address, port))
    sock.listen()
    return sock


def connect(server, source, address=None):
    host, port = server.getsockname()
    with socket.create_connection((address or host, port), 3):
        client, remote = server.accept()
        client.close()
        assert remote[0] == source, remote


def blocked(server, address=None):
    host, port = server.getsockname()
    try:
        with socket.create_connection((address or host, port), 1.5):
            raise AssertionError('unexpected WAN access')
    except TimeoutError:
        assert plan, 'expected explicit WAN rejection'
    except ConnectionRefusedError:
        assert not plan, 'expected silent WAN drop'


assert os.getuid() == 0 and os.getpid() == 2
assert [link['ifname'] for link in json.loads(run('ip', '-j', 'link'))] == ['lo']
router = os.open('/proc/self/ns/net', os.O_RDONLY)
Path('/etc/passwd').write_text('root:x:0:0:root:/tmp:/bin/false\n')
Path('/etc/group').write_text('root:x:0:\n')
lan = uci('network.lan.ipaddr')
bridge = uci('network.lan.device')
inside = uci('network.br_lan.ports')
outside = uci('network.wan.device')
assert (bridge, inside, outside) == ('br-lan', 'eth1', 'eth2')
assert uci('network.wan.proto') == 'dhcp' and uci('dhcp.wan.ignore') == '1'
assert uci('dhcp.lan.dhcpv4') == 'server' and uci('dhcp.resolver.rebind_protection') == '1'
subnet = ipaddress.ip_network(lan + '/' + uci('network.lan.netmask'), strict=False)
assert subnet.prefixlen == 24
first = subnet[int(uci('dhcp.lan.start'))]
last = first + int(uci('dhcp.lan.limit')) - 1
lease = uci('dhcp.lan.leasetime')
client = peer(inside)
provider = peer(outside)
ip('link', 'add', bridge, 'type', 'bridge')
ip('link', 'set', inside, 'master', bridge)
ip('link', 'set', bridge, 'up')
Path('/proc/sys/net/ipv4/ip_forward').write_text('1')
upstream = '192.0.2.1'
wan = '192.0.2.2'
interfaces = [{'interface': name, 'up': True, 'device': dev, 'l3_device': dev, 'ipv4-address': [{'address': addr, 'mask': 24}]} for name, dev, addr in [('lan', bridge, lan), ('wan', outside, wan)]]
Path('interfaces.json').write_text(json.dumps({'interface': interfaces}))
rules = run('utpl', '-L', '/usr/share/ucode', '-S', '/usr/share/firewall4/main.uc', env=dict(os.environ, ACTION='print'))
assert 'masquerade' in rules and 'Allow-DHCP-Renew' in rules
with ExitStack() as stack:
    with network(provider):
        ip('addr', 'add', upstream + '/24', 'dev', 'edge')
        dnsmasq(stack, 'wan', 'edge', wan, wan, '1h', '--address=/probe.test/1.1.1.1', '--address=/local.test/' + lan)
        external = listen(stack, upstream)
    assert dhcp(outside, upstream)[0] == wan
    ip('addr', 'add', lan + '/24', 'dev', bridge)
    run('nft', '-f', '-', input=rules)
    plan_path = Path(sys.argv[1]) / 'lan.json'
    plan = json.loads(plan_path.read_text()) if plan_path.exists() else None
    policy = 'DROP' if plan else 'REJECT'
    assert uci('firewall.outside.input') == uci('firewall.outside.forward') == policy
    assert uci('firewall.policy.forward') == policy
    options, overrides = reservations(plan) if plan else ([], {})
    dnsmasq(stack, 'lan', bridge, first, last, lease, '--server=' + upstream, '--stop-dns-rebind', *options)
    admin = listen(stack, '0.0.0.0')
    with network(client):
        address, duration = dhcp('edge', lan)
        assert first <= ipaddress.ip_address(address) <= last and duration == int(lease[:-1]) * 3600
        internal = listen(stack, address)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as dns:
            dns.settimeout(3)
            dns.connect((lan, 53))
            if plan:
                records = {name + '.lan': host['ip'] for name, host in plan['hosts'].items()}
                records[plan['hostname'] + '.lan'] = lan
                for name, expected in (records | overrides).items():
                    query = b''.join(bytes([len(label)]) + label.encode() for label in name.split('.')) + b'\0\0\1\0\1'
                    dns.send(bytes.fromhex('123601000001000000000000') + query)
                    answer = dns.recv(1500)
                    assert answer[6:8] == b'\0\1' and answer.endswith(socket.inet_aton(expected)), name
            dns.send(bytes.fromhex('123401000001000000000000') + b'\x05probe\x04test\0\0\1\0\1')
            answer = dns.recv(1500)
            assert answer[:2] == b'\x12\x34' and answer[6:8] == b'\0\1' and answer.endswith(socket.inet_aton('1.1.1.1'))
            dns.send(bytes.fromhex('123501000001000000000000') + b'\x05local\x04test\0\0\1\0\1')
            answer = dns.recv(1500)
            assert answer[:2] == b'\x12\x35' and answer[6:8] == b'\0\0'
        connect(external, wan)
        connect(admin, address, lan)
    connect(internal, lan)
    with network(provider):
        ip('route', 'add', str(subnet), 'via', wan)
        blocked(internal)
        blocked(admin, wan)
    if plan:
        clients = check_reservations(plan['hosts'])
        check_forwards(stack, clients['tai-lung'], plan['hosts']['tai-lung']['ip'])
    print(f'RD05: DNS and rebinding protection, LAN administration, NAT, WAN input and forwarding {policy} passed')
