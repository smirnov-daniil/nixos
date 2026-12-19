{self, ...}: {
  perSystem = {pkgs, ...}: {
    checks.sanctum-ttyd-vm = pkgs.testers.runNixOSTest {
      name = "sanctum-ttyd";
      qemu.forceAccel = true;
      nodes.machine = {
        lib,
        pkgs,
        ...
      }: let
        fixture = pkgs.writeText "terminal.json" (builtins.toJSON {ttyd = "fixture-only";});
      in {
        imports = [self.nixosModules.sanctum-ttyd];
        networking.useDHCP = false;
        networking.hosts."127.0.0.1" = ["terminal.example.org"];
        environment.systemPackages = [(pkgs.python3.withPackages (p: [p.websockets]))];
        environment.etc."check-terminal.py".text = ''
          import base64
          from websockets.sync.client import connect
          from websockets.exceptions import InvalidStatus

          url = "ws://terminal.example.org/ws"
          def session(auth, origin="http://terminal.example.org"):
              with connect(url, subprotocols=["tty"], origin=origin, additional_headers=auth, proxy=None, open_timeout=5) as ws:
                  ws.send(b'{"AuthToken":"","columns":80,"rows":24}')
                  assert ws.recv(timeout=4)

          try:
              session({})
          except InvalidStatus as e:
              assert e.response.status_code == 401
          else:
              raise AssertionError("Terminal accepted a connection without credentials")

          basic = base64.b64encode(b"test-login:fixture-only").decode()
          session({"Authorization": "Basic " + basic})
        '';
        users.users = {
          operator.isNormalUser = true;
          unrelated.isNormalUser = true;
        };
        sanctum = {
          domain = "example.org";
          terminalUser = "operator";
          ttyd.enable = true;
          ttyd.username = "test-login";
        };
        services.nginx.virtualHosts = lib.genAttrs ["example.org" "terminal.example.org"] (_: {
          forceSSL = lib.mkForce false;
          enableACME = lib.mkForce false;
        });
        sops = {
          age.keyFile = "/run/fixture/age-key";
          defaultSopsFile = "/run/fixture/terminal.json";
          defaultSopsFormat = "json";
          validateSopsFiles = false;
          useSystemdActivation = true;
        };
        systemd.services.sops-install-secrets.preStart = ''
          mkdir -p /run/fixture
          ${pkgs.age}/bin/age-keygen -o /run/fixture/age-key
          recipient=$(${pkgs.age}/bin/age-keygen -y /run/fixture/age-key)
          ${pkgs.sops}/bin/sops encrypt --age "$recipient" ${fixture} > /run/fixture/terminal.json
        '';
      };
      testScript = ''
        import base64
        from datetime import timedelta

        machine.start()
        machine.wait_for_unit("multi-user.target")
        machine.wait_for_unit("nginx.service")
        machine.wait_for_unit("ttyd.service")
        endpoint = "curl -fsS --noproxy '*' -H 'Host: terminal.example.org' http://127.0.0.1/"
        def response(auth: str, expected: int) -> None:
            code = machine.succeed(f"{endpoint.replace('-fsS', '-sS')} {auth} -o /dev/null -w '%{{http_code}}'")
            assert code == str(expected), code

        with subtest("Require nginx authentication for the terminal"):
            machine.wait_until_succeeds("test -S /run/ttyd/terminal.sock", timeout=timedelta(seconds=10))
            machine.succeed("runuser -u nginx -- test -w /run/ttyd/terminal.sock")
            machine.wait_until_succeeds(f"{endpoint} -u test-login:fixture-only >/dev/null", timeout=timedelta(seconds=15))
            response("", 401)
            response("-u test-login:wrong", 401)
            response("-u operator:fixture-only", 401)
            response("-u test-login:fixture-only", 200)
            machine.succeed("python /etc/check-terminal.py")
            machine.fail("curl -fsS --max-time 2 http://127.0.0.1:7681/")
            machine.fail("runuser -u unrelated -- curl -fsS --unix-socket /run/ttyd/terminal.sock http://localhost/")
            machine.fail("runuser -u unrelated -- test -r /run/ttyd-auth/htpasswd")
            args = machine.succeed("ps -C ttyd -o args=")
            logs = machine.succeed("journalctl -u ttyd -u ttyd-auth -u nginx --no-pager")
            assert "fixture-only" not in args + logs
            assert base64.b64encode(b"test-login:fixture-only").decode() not in logs

        with subtest("Rotate the synthetic password and fail closed"):
            machine.succeed("echo rotated-only >/run/secrets/ttyd; systemctl restart ttyd-auth.service")
            machine.wait_until_succeeds(f"{endpoint} -u test-login:rotated-only >/dev/null", timeout=timedelta(seconds=15))
            response("-u test-login:fixture-only", 401)
            machine.succeed("truncate -s0 /run/secrets/ttyd")
            machine.fail("systemctl restart ttyd-auth.service")
            machine.fail(f"{endpoint} -u test-login:rotated-only")
            machine.fail(f"{endpoint} -u test-login:")
      '';
    };
  };
}
