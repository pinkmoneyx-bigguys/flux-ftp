#!/usr/bin/env python3
"""Collects the messages of the Rust core for the translators.

The core sends its messages as English templates (msg!("... %1")). lupdate does not read Rust, so this script lists
the templates in src/app/backend/coremessages.h, where lupdate finds them in the context "Core".

    python scripts/core-messages.py           rewrite the header
    python scripts/core-messages.py --check   only say whether it is up to date
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HEADER = ROOT / "src" / "app" / "backend" / "coremessages.h"


def templates():
    found = set()
    for path in sorted((ROOT / "core" / "src").glob("*.rs")):
        if path.name == "tests.rs":
            continue
        source = path.read_text("utf-8").split("\n#[cfg(test)]")[0]
        found.update(re.findall(r'msg!\(\s*"((?:[^"\\]|\\.)*)"', source))
    return sorted(found)


def main():
    lines = [
        "#pragma once",
        "",
        "// Made by scripts/core-messages.py from core/src: the messages of the core, for lupdate. Do not edit.",
        "#include <QtGlobal>",
        "",
        "[[maybe_unused]] static const char *const coreMessages[] = {",
        *(f'    QT_TRANSLATE_NOOP("Core", "{t}"),' for t in templates()),
        "};",
        "",
    ]
    text = "\n".join(lines)
    if "--check" in sys.argv:
        fresh = HEADER.exists() and HEADER.read_text("utf-8") == text
        print("up to date" if fresh else "coremessages.h is out of date: run scripts/core-messages.py")
        return 0 if fresh else 1
    HEADER.write_text(text, "utf-8", newline="\n")
    print(f"{len(lines) - 8} messages")
    return 0


if __name__ == "__main__":
    sys.exit(main())
