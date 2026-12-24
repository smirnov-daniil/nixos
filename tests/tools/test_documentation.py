import json
import os
import re
import subprocess
import unittest
from pathlib import Path
from urllib.parse import unquote, urlsplit


ROOT = Path(__file__).resolve().parents[2]


def guides():
    for name in ("README.md", "AGENTS.md", "CLAUDE.md"):
        yield ROOT / name
    for folder in ("docs", "hosts", "nixos", "packages"):
        for directory, children, files in os.walk(ROOT / folder):
            children[:] = [name for name in children if not name.startswith(".") and name not in {"secrets", "node_modules"}]
            for name in files:
                path = Path(directory) / name
                if (name == "README.md" or folder == "docs" and name.endswith(".md")) and not path.is_symlink():
                    yield path


class DocumentationTests(unittest.TestCase):
    def test_local_links(self):
        pages = {path: re.sub(r"^```.*?^```", "", path.read_text(), flags=re.M | re.S) for path in guides()}
        anchors = {
            path: {re.sub(r"[^\w -]", "", title.lower()).replace(" ", "-")
                   for title in re.findall(r"^#+ (.+)$", page, re.M)}
            for path, page in pages.items()
        }
        for page, text in pages.items():
            for link in re.findall(r"\]\(([^\s)]+)\)", text):
                url = urlsplit(link)
                if url.scheme or url.netloc:
                    continue
                with self.subTest(page=page.relative_to(ROOT), link=link):
                    target = (page.parent / unquote(url.path)).resolve() if url.path else page
                    self.assertTrue(target.is_relative_to(ROOT) and target.exists())
                    if url.fragment and target in anchors:
                        self.assertIn(unquote(url.fragment), anchors[target])

    def test_host_guide(self):
        guide = (ROOT / "docs/README.md").read_text()
        hosts = subprocess.check_output(
            ["nix", "eval", "--offline", "--impure", "--json", "--expr", "(import ./tools/_sources.nix).hostNames ./."],
            cwd=ROOT, text=True,
        )
        table = guide.split("## Хосты\n", 1)[1].split("\n### ", 1)[0]
        self.assertEqual(sorted(re.findall(r"^\| `([^`]+)` \|", table, re.M)), json.loads(hosts))
