#!/usr/bin/env python3
import pathlib
import re
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
LITERAL = re.compile(r'(?<!#)"""\n(.*?)\n\s*"""', re.S)
JS_HINT = re.compile(r'\bdocument\b|\bwindow\b|=>|\bconst\b|\bfunction\b')


def unescape(swift: str) -> str:
    out, i = [], 0
    while i < len(swift):
        c = swift[i]
        if c != "\\":
            out.append(c)
            i += 1
            continue
        n = swift[i + 1]
        if n == "(":
            depth, j = 1, i + 2
            while depth:
                depth += {"(": 1, ")": -1}.get(swift[j], 0)
                j += 1
            out.append("0")
            i = j
            continue
        out.append({"n": "\n", "t": "\t", "0": "\0", "\\": "\\", '"': '"', "'": "'"}.get(n, n))
        i += 2
    return "".join(out)


def main() -> int:
    failures = checked = 0
    with tempfile.TemporaryDirectory() as tmp:
        for path in sorted((ROOT / "Sources").glob("*.swift")):
            text = path.read_text()
            for match in LITERAL.finditer(text):
                body = unescape(match.group(1))
                if not JS_HINT.search(body):
                    continue
                line = text.count("\n", 0, match.start()) + 1
                js = pathlib.Path(tmp) / f"{path.stem}_{line}.js"
                js.write_text("(async function () {\n" + body + "\n});\n")
                result = subprocess.run(["node", "--check", str(js)], capture_output=True, text=True)
                checked += 1
                if result.returncode:
                    failures += 1
                    detail = "\n".join(result.stderr.strip().splitlines()[:5])
                    print(f"::error file=Sources/{path.name},line={line}::JavaScript syntax error\n{detail}\n")
    print(f"{checked} embedded scripts checked, {failures} failed")
    return 1 if failures or not checked else 0


if __name__ == "__main__":
    sys.exit(main())
