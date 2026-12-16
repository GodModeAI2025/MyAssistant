"""Check the published file set and local links without a browser or network."""
from collections import Counter
from html.parser import HTMLParser
from pathlib import Path
import re
from urllib.parse import unquote, urlparse


ROOT = Path(__file__).resolve().parents[1]
SITE = ROOT / "docs"


def require(condition, reason):
    if not condition:
        raise SystemExit(f"Site check failed: {reason}")


def local(base, reference):
    path = (base / unquote(urlparse(reference).path)).resolve()
    require(ROOT in path.parents or path == ROOT, f"outside project: {reference}")
    require(path.exists(), f"missing {path}")
    if path.is_file():
        require(path.stat().st_size, f"empty file: {path}")


class Preview(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = set()
        self.references = set()
        self.choices = {name: Counter() for name in ("data-animal", "data-case", "data-preview")}

    def handle_starttag(self, tag, attrs):
        values = dict(attrs)
        require(tag not in ("audio", "video", "iframe", "object"), f"unexpected {tag}")
        if tag == "img":
            require("alt" in values, "missing alt attribute")
        if "id" in values:
            name = values["id"]
            require(name not in self.ids, f"duplicate id {name}")
            self.ids.add(name)
        for key in ("aria-controls", "aria-describedby", "aria-labelledby"):
            self.references.update(values.get(key, "").split())
        for key, counts in self.choices.items():
            if key in values:
                counts[values[key]] += 1
        for key in ("href", "src"):
            target = values.get(key)
            if not target:
                continue
            if target.startswith("#"):
                self.references.add(target[1:])
            elif target.startswith("https://"):
                require(tag == "a" or (tag == "link" and values.get("rel") == "canonical"),
                        f"external dependency: {target}")
                require(not target.startswith("https://testflight.apple.com/join/"),
                        "unexpected public TestFlight invite")
            else:
                local(SITE, target)


page = Preview()
page.feed((SITE / "index.html").read_text(encoding="utf-8"))
page.close()
script = (SITE / "lumi.js").read_text(encoding="utf-8")
page.references.update(re.findall(r'byId\("([\w-]+)"\)', script))
require(page.references <= page.ids, f"unknown IDs: {page.references - page.ids}")
animals = ("bird", "squirrel")
require(page.choices["data-animal"] == Counter(animals), "animal selector")
for key in ("data-case", "data-preview"):
    require(page.choices[key] == Counter(("travel", "pack", "math")), key)

frames = set()
for animal in animals:
    names = ["body", "kind", "drowsy", "blink", "left", "right"]
    if animal == "squirrel":
        names.append("tail")
    for action in ("build", "count", "joy", "read", "think", "write"):
        names.extend(f"{action}{i}" for i in range(12))
        names.append(action + "-sheet")
        track = ROOT / "Resources" / "Motion" / animal / (action + ".lumi")
        with track.open("rb") as binary:
            count = int.from_bytes(binary.read(8)[4:], "little")
        require(f"{action}:{count}" in script, "stale timeline " + action)
    for name in names:
        path = SITE / "media" / animal / (name + ".webp")
        local(path.parent, path.name)
        with path.open("rb") as stream:
            header = stream.read(12)
        require(header[:4] == b"RIFF" and header[8:] == b"WEBP", f"invalid WebP: {path}")
        frames.add(path)
require(frames == set(SITE.rglob("*.webp")), "unexpected animation files")

guides = [ROOT / "README.md", *sorted((ROOT / "Service").glob("*.md")), ROOT / "Vendor/NobodyWho/README.md",
          *sorted((ROOT / "Documentation").glob("*.md"))]
for guide in guides:
    for dest, image in re.findall(r'\]\(([^)]+)\)|<img src="([^"]+)"', guide.read_text(encoding="utf-8")):
        ref = dest or image
        if ref.startswith("#"):
            headings = re.findall(r"^#+ (.+)$", guide.read_text(encoding="utf-8"), flags=re.M)
            anchors = {re.sub(r"[^\w -]", "", h.lower()).replace(" ", "-") for h in headings}
            require(unquote(ref[1:]) in anchors, f"unknown heading in {guide.name}: {ref}")
        elif not urlparse(ref).scheme:
            local(guide.parent, ref)
print(f"Verified both animals, three demos, {len(frames)} WebP files and local links in {len(guides)} guides.")
