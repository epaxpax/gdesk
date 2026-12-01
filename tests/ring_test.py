#!/usr/bin/env python3
import json
import pathlib
import re
import subprocess
import sys
import tempfile

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from check_js import ROOT, unescape

SOURCE = (ROOT / "Sources" / "Watchers.swift").read_text()
HOOK = unescape(re.search(r'static let callHook = """\n(.*?)\n\s*"""', SOURCE, re.S).group(1))

CASES = [
    {"name": "hu, new label", "buttons": [["Elutasítás", "Elutasítás", "Elutasítás"], ["Hívásfogadás", "Hívás fogadása", "Hívás\nfogadása"]],
     "body": "Hívás tőle: Viktor Falcsik\nElutasítás\nHívás\nfogadása", "ring": True, "caller": "Viktor Falcsik"},
    {"name": "hu, old label", "buttons": [["Elutasítás", "", "Elutasítás"], ["Fogadás", "", "Fogadás"]],
     "body": "Hívás tőle: Kiss Anna\nElutasítás\nFogadás", "ring": True, "caller": "Kiss Anna"},
    {"name": "en", "buttons": [["Decline", "", "Decline"], ["Answer", "", "Answer"]],
     "body": "Call from Jane Doe\nDecline\nAnswer", "ring": True, "caller": "Jane Doe"},
    {"name": "decline only", "buttons": [["Elutasítás", "", "Elutasítás"]], "body": "Elutasítás", "ring": None},
    {"name": "no call", "buttons": [["Chat", "", "Chat"]], "body": "Home", "ring": None},
]

HARNESS = """
const cases = %s;
const hook = %s;
const results = [];
for (const c of cases) {
  const posts = [];
  const timers = [];
  const mk = ([aria, tip, text]) => ({ innerText: text, title: '',
    getAttribute: (k) => ({ 'aria-label': aria || null, 'data-tooltip': tip || null })[k] ?? null });
  const document = { querySelectorAll: () => c.buttons.map(mk), body: { innerText: c.body }, images: [] };
  const window = { webkit: { messageHandlers: { gdeskWatch: { postMessage: (m) => posts.push(m) } } },
    addEventListener: () => {} };
  const location = { host: 'meet.google.com' };
  const setInterval = (fn) => timers.push(fn);
  new Function('window', 'document', 'location', 'setInterval', hook)(window, document, location, setInterval);
  timers.forEach((t) => t());
  const ring = posts.find((p) => p.type === 'ring');
  results.push({ name: c.name, ring: ring ? ring.active : null, caller: ring ? ring.caller : null });
}
console.log(JSON.stringify(results));
"""

def main() -> int:
    with tempfile.NamedTemporaryFile("w", suffix=".js", delete=False) as f:
        f.write(HARNESS % (json.dumps(CASES), json.dumps(HOOK)))
    out = subprocess.run(["node", f.name], capture_output=True, text=True)
    if out.returncode:
        print(out.stderr)
        return 1
    failures = 0
    for case, got in zip(CASES, json.loads(out.stdout)):
        ok = got["ring"] == case["ring"] and (case.get("caller") is None or got["caller"] == case["caller"])
        failures += not ok
        print(f"{'ok  ' if ok else 'FAIL'} {case['name']}: ring={got['ring']} caller={got['caller']!r}")
    print(f"{len(CASES)} ring cases, {failures} failed")
    return 1 if failures else 0

if __name__ == "__main__":
    sys.exit(main())
