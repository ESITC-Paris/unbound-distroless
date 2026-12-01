#!/usr/bin/env bash
# The Docker Hub overview of an image, made from a README of this repository.
# Docker Hub shows one Markdown page per repository, resolves no
# repository-relative link, and refuses more than 25 000 bytes — which
# updater/README.md exceeds. So:
#   - every relative link is pointed at the file on GitHub;
#   - the README is kept whole when it fits; when it does not, whole `## `
#     sections are kept, in order, for as long as they fit, and the page ends
#     by naming the sections left out, with a link to the full document. A
#     section is never cut in the middle, and nothing is dropped silently;
#   - when sections are left out, the links to an anchor of the page
#     (`#variables`) go to the GitHub document too, where every anchor exists.
#
# Usage: dockerhub-overview.sh <readme>      prints the overview on stdout
#   <readme>   path of the README, relative to the repository root, which is
#              the working directory (updater/README.md)
# Environment:
#   REPO_URL   default https://github.com/ESITC-Paris/unbound-distroless
#   MAX_BYTES  default 25000 (Docker Hub's limit on the full description)
# Exit 1, with the reason on stderr, when the file is missing or when not
# even the text before the second `## ` heading fits.
set -euo pipefail

[ $# -eq 1 ] || { echo "::error::usage: dockerhub-overview.sh <readme>" >&2; exit 1; }
[ -f "$1" ] || { echo "::error::dockerhub-overview.sh: $1 does not exist" >&2; exit 1; }

README="$1" REPO_URL="${REPO_URL:-https://github.com/ESITC-Paris/unbound-distroless}" \
MAX_BYTES="${MAX_BYTES:-25000}" python3 - <<'PY'
import os, posixpath, re, sys

readme = os.environ["README"]
blob = os.environ["REPO_URL"].rstrip("/") + "/blob/main/"
limit = int(os.environ["MAX_BYTES"])
here = posixpath.dirname(readme)
full_url = blob + posixpath.normpath(readme)

LINK = re.compile(r"\]\(([^)\s]+)")


def rewrite(line, anchors_too):
    def one(m):
        target = m.group(1)
        if re.match(r"[a-z][a-z0-9+.-]*:", target):       # https:, mailto:
            return m.group(0)
        if target.startswith("#"):
            return "](" + full_url + target if anchors_too else m.group(0)
        path, sep, frag = target.partition("#")
        return "](" + blob + posixpath.normpath(posixpath.join(here, path)) + sep + frag
    return LINK.sub(one, line)


def build(anchors_too):
    """The README as sections: [heading or None, text]. Fenced code is left
    as written, and a `## ` inside a fence is not a heading."""
    sections, fence = [[None, ""]], False
    for line in open(readme, encoding="utf-8").read().splitlines(keepends=True):
        if re.match(r"[ \t]*(```|~~~)", line):
            fence = not fence
        elif not fence:
            if line.startswith("## "):
                sections.append([line[3:].strip(), ""])
            line = rewrite(line, anchors_too)
        sections[-1][1] += line
    return sections


def size(text):
    return len(text.encode("utf-8"))


sections = build(False)
whole = "".join(text for _, text in sections)
if size(whole) <= limit:
    sys.stdout.write(whole)
    sys.exit(0)

sections = build(True)
for kept in range(len(sections) - 1, 0, -1):
    left_out = ", ".join(f"**{title}**" for title, _ in sections[kept:])
    footer = (
        "\n---\n\n"
        "Docker Hub limits the length of this page, which stops here. "
        f"The full document is on [GitHub]({full_url}), with the sections "
        f"left out of this page: {left_out}.\n"
    )
    page = "".join(text for _, text in sections[:kept]).rstrip("\n") + "\n" + footer
    # At least one `## ` section besides the introduction: an overview that
    # is only a title and a footer says nothing.
    if kept >= 2 and size(page) <= limit:
        sys.stdout.write(page)
        sys.exit(0)

sys.exit(f"::error::dockerhub-overview.sh: {readme} does not fit in {limit} bytes even cut after its first section")
PY
