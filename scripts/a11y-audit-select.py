"""Picks the accessibility checks for the changed files (scripts/a11y-audit.sh).

    git diff --name-only ... | python3 -I scripts/a11y-audit-select.py ios|web

Reads scripts/a11y-audit-map.txt; the longest matching prefix decides per
file. Prints ALL, or one check per line (ios: "Class/test" or "Class",
web: a route, "/" = start page), or nothing when no check covers the
changes. Notes for the user (unmapped files, unknown tests) go to stderr.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
MAP = ROOT / "scripts" / "a11y-audit-map.txt"
UI_TESTS = ROOT / "BlindensportGrazUITests"


def load_map() -> list[tuple[str, list[str]]]:
    rules = []
    for line in MAP.read_text().splitlines():
        line = line.split("#", 1)[0].strip()
        if line:
            prefix, *checks = line.split()
            rules.append((prefix, checks))
    return rules


def ios_check_exists(check: str) -> bool:
    cls, _, test = check.partition("/")
    source = UI_TESTS / f"{cls}.swift"
    if not source.exists():
        return False
    return not test or re.search(rf"\bfunc {re.escape(test)}\(", source.read_text()) is not None


def main() -> int:
    area = sys.argv[1]
    rules = load_map()
    selected: list[str] = []
    for path in filter(None, (line.strip() for line in sys.stdin)):
        matches = [(p, c) for p, c in rules if path == p or (p.endswith("/") and path.startswith(p))]
        if not matches:
            print(f"{path}: not in scripts/a11y-audit-map.txt, so every {area} check runs", file=sys.stderr)
            print("ALL")
            return 0
        prefix, checks = max(matches, key=lambda m: len(m[0]))
        for check in checks:
            if check == "all":
                print(f"{path}: shared ({prefix}), so every {area} check runs", file=sys.stderr)
                print("ALL")
                return 0
            if check == "none":
                continue
            kind, _, name = check.partition(":")
            if kind != area:
                continue
            if kind == "ios" and not ios_check_exists(name):
                print(f"a11y-audit-map.txt names {check}, which doesn't exist, so every ios check runs", file=sys.stderr)
                print("ALL")
                return 0
            if name not in selected:
                selected.append(name)
    # A whole class makes its single tests redundant.
    classes = {c for c in selected if "/" not in c}
    for check in selected:
        if check.split("/")[0] not in classes or "/" not in check:
            print(check)
    return 0


if __name__ == "__main__":
    sys.exit(main())
