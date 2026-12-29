"""Stage or check Demo Haddock output against the archive-built dependencies."""
from functools import cache
import json
from pathlib import Path
import re
import sys
from urllib.parse import unquote, urlsplit

DEMO = "alpaca-trading-demo"
PACKAGE = DEMO + "-0.1.0.0"
SIBLINGS = {
    "alpaca-trading-api-0.1.0.0": Path("../alpaca-trading-api/dist/doc/html/alpaca-trading-api"),
    "alpaca-trading-client-0.1.0.0": Path("../alpaca-trading-client/dist/doc/html/alpaca-trading-client-0.1.0.0-docs"),
}


def stage(directory, stack):
    # Stack calculates links from the package root, one level above the exe.
    if stack:
        for page in [*directory.glob("*.html"), directory / "doc-index.json"]:
            html = page.read_text()
            page.write_text(re.sub(r'(href=\\?"\.\./)(?!\.\./)', r'\1../', html))

    # Haddock 2.31 emits local self-links for inherited methods without IDs.
    page = directory / "Receipt.html"
    html = page.read_text()
    for method in set(re.findall(r'<a href="#v:([^"]+)" class="selflink">#</a>', html)):
        if f'id="v:{method}"' not in html:
            key = re.escape(method)
            html = re.sub(fr'<a href="#v:{key}" class="selflink">#</a>', '', html)
            html = re.sub(fr'<a href="#v:{key}">([^<]+)</a>', r'\1', html)
    page.write_text(html)


def html_links(html):
    return re.findall(r'(?:href|src)="([^"]+)"', html)


def links(root):
    for name in ("README.md", "GUIDE.md", "FIXTURES.md", "CHANGELOG.md"):
        guide = root / name
        for link in re.findall(r"\]\(([^)]+)\)", guide.read_text()):
            yield guide, link
    docs = root / DEMO
    for page in docs.rglob("*.html"):
        for link in html_links(page.read_text()):
            yield page, link
    for css in docs.rglob("*.css"):
        for link in re.findall(r'url\(([^)]+)\)', css.read_text()):
            yield css, link.strip(" \"'")
    for entry in json.loads((docs / "doc-index.json").read_text()):
        yield docs / "doc-index.json", entry["link"]
        for link in html_links(entry["display_html"]):
            yield docs / (entry["module"] + ".html"), link


@cache
def anchors(page):
    return set(re.findall(r'\bid="([^"]+)"', page.read_text()))


def check(root, stack_root, stack):
    docs = root / DEMO
    hoogle = (docs / (DEMO + ".txt")).read_text()
    for module, name in (("Main", "main"), ("Walkthrough", "transcript"),
                         ("Check", "paperCheck"), ("Receipt", "render")):
        if f"v:{name}" not in anchors(docs / (module + ".html")) or f"\n{name} :: " not in hoogle:
            sys.exit("missing documentation for " + name)
    receipt = html_links((docs / "Receipt.html").read_text())
    for short, name, anchor in (("api", "Read", "Failure"), ("client", "Paper", "PaperError")):
        package = f"alpaca-trading-{short}-0.1.0.0"
        prefix = f"../../{package}/" if stack else f"/package/{package}/docs/"
        required = prefix + f"Alpaca-Trading-{name}.html#t:{anchor}"
        if required not in receipt:
            sys.exit("missing sibling reference " + required)

    count = 0
    for page, link in links(root):
        url = urlsplit(link)
        if url.scheme in ("http", "https"):
            continue
        path, anchor = unquote(url.path), unquote(url.fragment)
        # Model Hackage's routes locally. Use Cabal's actual sibling pages
        # and the matching compiler docs installed by Stack.
        if not stack and path == "/package/" + PACKAGE:
            target = root / "README.md"
        elif not stack and (route := re.fullmatch(r"/package/([^/]+)/docs/(.+)", path)):
            package, file = route.groups()
            target = SIBLINGS.get(package, stack_root / package) / file
        elif url.scheme or url.netloc or path.startswith("/"):
            sys.exit(f"{page}: unexpected link {link}")
        else:
            target = page.parent / path if path else page
        if not target.is_file() or (anchor and anchor not in anchors(target)):
            sys.exit(f"{page}: missing target {link} at {target}")
        count += 1
    print(f"PASS {root}: HTML, Hoogle and {count} local documentation links")


prepare = sys.argv[1:2] == ["--stage"]
bundle, stack_docs = map(Path, sys.argv[2:] if prepare else sys.argv[1:])
for root, stack in ((bundle, False), (stack_docs.parent, True)):
    if prepare:
        stage(root / DEMO, stack)
    check(root, stack_docs.parent.parent, stack)
