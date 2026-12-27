import json
from pathlib import Path
import subprocess
import unittest

from tree_sitter import Language, Parser
import tree_sitter_nix


ROOT = Path(__file__).resolve().parents[2]
PARSER = Parser(Language(tree_sitter_nix.language()))
LITERALS = {
    "attrset_expression", "binding_set", "binding", "attrpath", "identifier", "list_expression",
    "string_expression", "indented_string_expression", "string_fragment", "escape_sequence", "dollar_escape",
    "integer_expression", "float_expression", "comment",
}


def check_literal(node):
    if node.type == "attrpath":
        for key in node.named_children:
            if key.type == "comment":
                continue
            if key.type == "string_expression" and any(part.type != "string_fragment" for part in key.named_children):
                raise ValueError("expected a static key")
            if key.text.strip(b'"') in (b"imports", b"require", b"disabledModules", b"_module", b"_type", b"_class", b"_file"):
                raise ValueError("module directives do not belong in data")
    if node.type == "variable_expression" and node.text in (b"true", b"false", b"null"):
        return
    if node.type == "unary_expression" and node.children[0].type == "-":
        if node.child_by_field_name("argument").type in ("integer_expression", "float_expression"):
            return
    if node.type == "string_fragment" and b"/nix/store/" in node.text:
        raise ValueError(f"line {node.start_point.row + 1}: store paths belong in the implementation")
    if node.type not in LITERALS:
        raise ValueError(f"line {node.start_point.row + 1}: expected literal data, found {node.type}")
    for child in node.named_children:
        check_literal(child)


def check_data(source):
    root = PARSER.parse(source).root_node
    value = root.child_by_field_name("expression")
    if root.has_error or value is None or value.type != "attrset_expression":
        raise ValueError("expected a literal Nix attribute set")
    check_literal(value)


class DataTests(unittest.TestCase):
    def test_machine_and_profile_files(self):
        files = subprocess.check_output([
            "nix", "eval", "--offline", "--impure", "--json", "--expr",
            "(import ./tools/_sources.nix).dataFiles ./.",
        ], cwd=ROOT)
        for path in json.loads(files):
            with self.subTest(path=path):
                check_data(Path(path).read_bytes())
                subprocess.run(["nix-instantiate", "--parse", path], check=True, stdout=subprocess.DEVNULL)

    def test_literals(self):
        check_data(b'{ a."b-c" = [true false null 10 1.25 { x = -2; }]; s = "hello"; }')

    def test_reject_computed_values(self):
        for value in ("x: x", "rec { x = 1; }", "let x = 1; in { inherit x; }", '{ "imports" = []; }', "{ x._type = 1; }", "[1]", "{ x = ; }"):
            with self.subTest(value=value), self.assertRaises(ValueError):
                check_data(value.encode())
        for value in ("config.name", "import ./x.nix", "builtins.toString 1", "./foo", "1 + 1", "!true", '"/nix/store/abc"',
                      '"${1}"', "{ ${key} = 1; }", "{ inherit x; }", "lib.mkForce false", "[ (f 1) ]"):
            with self.subTest(value=value), self.assertRaises(ValueError):
                check_data(f"{{ nested.value = {value}; }}".encode())
