import errno
import ipaddress
import json
import os
from contextlib import contextmanager, ExitStack
from pathlib import Path
import socket
import struct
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


def dhcp(device, server):
    mac = bytes.fromhex(json.loads(run('ip', '-j', 'link', 'show', device))[0]['address'].replace(':', ''))
    xid = os.urandom(4)
    header = struct.pack('!BBBB4sHH16x16s192x4s', 1, 1, 6, 0, xid, 0, 0x8000, mac, bytes.fromhex('63825363'))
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


def listen(stack, address):
    sock = stack.enter_context(socket.socket())
    sock.settimeout(3)
    sock.bind((address, 0))
    sock.listen()
    return sock


def connect(server, source, address=None):
    host, port = server.getsockname()
    with socket.create_connection((address or host, port), 3):
        client, remote = server.accept()
        client.close()
        assert remote[0] == source, remote


def rejected(server, address=None):
    host, port = server.getsockname()
    try:
        with socket.create_connection((address or host, port), 3):
            raise AssertionError('unexpected WAN access')
    except ConnectionRefusedError as error:
        assert error.errno == errno.ECONNREFUSED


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
    dnsmasq(stack, 'lan', bridge, first, last, lease, '--server=' + upstream, '--stop-dns-rebind')
    admin = listen(stack, '0.0.0.0')
    with network(client):
        address, duration = dhcp('edge', lan)
        assert first <= ipaddress.ip_address(address) <= last and duration == int(lease[:-1]) * 3600
        internal = listen(stack, address)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as dns:
            dns.settimeout(3)
            dns.connect((lan, 53))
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
        rejected(internal)
        rejected(admin, wan)
    print('RD05: DNS and rebinding protection, LAN administration, NAT, WAN input and forwarding rejection passed')
