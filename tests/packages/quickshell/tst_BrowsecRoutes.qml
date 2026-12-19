import QtTest
import "../../../packages/quickshell/Services/BrowsecRoutes.js" as Routes

TestCase {
    name: "BrowsecRoutes"

    function test_applications() {
        compare(Routes.applications([
            {name: "Zed", command: ["/bin/zeditor", "--new"]},
            {name: "Browser", command: ["/usr/bin/env", "LANG=en", "/bin/firefox", "%u"]},
            {name: "Hidden", command: ["skip"], noDisplay: true},
            {name: "Empty", command: []}
        ]), [
            {text: "Browser", detail: "firefox", value: "firefox"},
            {text: "Zed", detail: "zeditor", value: "zeditor"}
        ]);
    }

    function test_ambiguous_commands() {
        compare(Routes.applications([
            {name: "Game", command: ["/bin/flatpak", "run", "game"]},
            {name: "Reader", command: ["env", "A=1", "/bin/flatpak", "run", "reader"]},
            {name: "Script", command: ["/usr/bin/python3.12", "/app.py"]},
            {name: "Generic", command: ["sh", "-c", "run"]},
            {name: "One", command: ["/opt/one/bin/player"]},
            {name: "Two", command: ["/opt/two/bin/player"]},
            {name: "Three", command: ["/bin/player"]},
            {name: "Malformed"},
            {name: "Editor", command: ["editor"]},
            {name: "Editor", command: ["editor", "%f"]}
        ]), [{text: "Editor", detail: "editor", value: "editor"}]);
    }

    function test_routing() {
        const data = {enabled: true, state: "blocked", mode: "all", default: "best", rules: [], countries: []};
        verify(Routes.validRouting(data));
        verify(!Routes.validRouting(Object.assign({}, data, {state: 42})));
        verify(!Routes.validRouting(Object.assign({}, data, {rules: [null]})));
        verify(!Routes.validRouting(Object.assign({}, data, {countries: [false]})));
        verify(!Routes.validRouting(Object.assign({}, data, {rules: [{kind: "pid", value: 123, route: "best"}]})));
    }

    function test_processes() {
        compare(Routes.processes([
            {name: "firefox", pid: 123, id: "123:789"},
            {name: "firefox", pid: 234, id: "234:890"},
            {name: "missing", pid: 456}
        ]), [
            {text: "firefox", detail: "PID 123", value: "firefox", id: "123:789"},
            {text: "firefox", detail: "PID 234", value: "firefox", id: "234:890"}
        ]);
    }
}
