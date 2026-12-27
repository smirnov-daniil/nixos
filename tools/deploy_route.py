import ipaddress
import json
import re
import socket
import subprocess
import sys


PRIVATE = tuple(map(ipaddress.ip_network, ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")))


def run(*args):
    return subprocess.run(args, capture_output=True, text=True, timeout=8, check=True).stdout


def tailscale_address(host):
    output = run("tailscale", "ping", "--c=3", "--timeout=2s", "--until-direct", host)
    match = re.search(r"^pong from .* via ([0-9.]+):[0-9]+ in ", output, re.MULTILINE)
    if not match:
        raise ValueError("no direct IPv4 endpoint")
    return match[1]


def check_local(address):
    ip = ipaddress.IPv4Address(address)
    if not any(ip in prefix for prefix in PRIVATE):
        raise ValueError("expected a private LAN IPv4 address")
    route, = json.loads(run("ip", "-j", "-4", "route", "get", address))
    if "gateway" in route or route.get("type", "unicast") != "unicast":
        raise ValueError("destination is not on-link")
    link, = json.loads(run("ip", "-j", "addr", "show", "dev", route["dev"]))
    if link["link_type"] == "ether" and "UP" in link["flags"]:
        for addr in link["addr_info"]:
            if addr["family"] != "inet":
                continue
            local = ipaddress.ip_interface(f"{addr['local']}/{addr['prefixlen']}")
            if ip in local.network and ip not in (local.ip, local.network.network_address, local.network.broadcast_address):
                return
    raise ValueError("destination is not on a connected LAN")


def select(host, mode, address, port, probe):
    if not address and probe not in ("", "tailscale-ping"):
        raise SystemExit("Unknown mesh route probe")
    try:
        if not address:
            if not probe:
                raise ValueError("mesh has no direct IPv4 probe")
            address = tailscale_address(host)
        check_local(address)
        if mode == "lan":
            with socket.create_connection((address, int(port)), timeout=3):
                pass
        return address
    except (ValueError, KeyError, TypeError, OSError, subprocess.SubprocessError) as error:
        if mode == "lan":
            raise SystemExit(f"LAN unavailable: {error}") from error
        return ""


if __name__ == "__main__":
    print(select(*sys.argv[1:]))
