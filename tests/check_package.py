"""Run with Python 3.11+ against a checkout or an unpacked plugin archive."""

import tomllib
import xml.etree.ElementTree as ET
from pathlib import Path

root = Path(__file__).resolve().parents[1]
manifest = tomllib.loads((root / "plugin.toml").read_text(encoding="utf-8"))
opener, = (block for block in manifest["blocks"] if block["id"] == "menu-open")
assert opener["title"] == "Neovim" and opener["files"] == ["*"]
assert opener["palette"] is False
assert manifest["icon"] == "neovim"
assert opener["icon"] == "neovim-menu"

for name in (manifest["icon"], opener["icon"]):
    icon = root / manifest["icons"][name]
    assert icon.resolve().is_relative_to(root) and icon.suffix == ".svg"
    assert icon.stat().st_size <= 32 * 1024
    svg = ET.fromstring(icon.read_text(encoding="utf-8"))
    assert svg.tag == "{http://www.w3.org/2000/svg}svg"
    _, _, width, height = map(float, svg.attrib["viewBox"].split())
    assert width > 0 and height > 0
    path = svg.find("{http://www.w3.org/2000/svg}path")
    assert path is not None and path.get("d")
    if name == opener["icon"]:
        assert path.get("fill") == "currentColor"
        assert (icon.parent / "Boxicons-LICENSE.txt").is_file()
