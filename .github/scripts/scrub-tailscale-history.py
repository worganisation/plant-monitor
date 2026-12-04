from pathlib import Path
import os
import re
import stat
import tempfile

history = Path.home() / ".bash_history"
if not history.exists():
    raise SystemExit(0)
credential = re.compile(rb"tskey-(?:auth|api|client)-[A-Za-z0-9_=-]{30,}")
original = history.read_bytes()
lines = original.splitlines(keepends=True)
new_lines = []
count = 0
for line in lines:
    if credential.search(line):
        count += 1
        if new_lines and re.fullmatch(rb"#[0-9]{9,}\r?\n", new_lines[-1]):
            new_lines.pop()
    else:
        new_lines.append(line)
if count:
    updated = b"".join(new_lines)
    with tempfile.NamedTemporaryFile(dir=history.parent, prefix=".history-cleanup-", delete=False) as temp:
        path = Path(temp.name)
        temp.write(updated)
        os.fchmod(temp.fileno(), stat.S_IMODE(history.stat().st_mode))
    try:
        if history.read_bytes() != original:
            raise SystemExit("History changed before cleanup could be written")
        os.replace(path, history)
    finally:
        path.unlink(missing_ok=True)
if credential.search(history.read_bytes()):
    raise SystemExit("Tailscale credential remains in Bash history")
print(f"Verified Bash history; removed {count} record(s).")
