#!/home/s8/Babel/.venv/bin/python
"""Parse Verilog file_list.f into structured file list."""
import json, sys
from pathlib import Path

def _strip_inline_comment(line: str) -> str:
    """Remove a trailing inline `# ...` or `// ...` comment.

    Full-line comments are handled by the caller (startswith '#'). Paths in this
    harness never contain '#' or '//' (relative `unit/mod.sv` form), so splitting
    on the first occurrence is safe. This prevents `path.sv # note` from being
    silently dropped just because it no longer endswith('.sv')."""
    for marker in ("#", "//"):
        idx = line.find(marker)
        if idx != -1:
            line = line[:idx]
    return line.strip()


def parse(filelist_path: str) -> dict:
    files = []
    includes = []
    defines = []
    for line in Path(filelist_path).read_text().splitlines():
        line = line.strip()
        if not line or line.startswith(("#", "//")):
            continue
        line = _strip_inline_comment(line)
        if not line:
            continue
        if line.startswith("+incdir+"):
            includes.append(line[8:].strip("+"))
        elif line.startswith("+define+"):
            defines.append(line[8:])
        elif line.endswith((".v", ".sv", ".svh")):
            files.append(line)
    return {"files": files, "includes": includes, "defines": defines, "file_count": len(files)}

if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(f"Usage: {sys.argv[0]} <file_list.f>", file=sys.stderr)
        sys.exit(1)
    print(json.dumps(parse(sys.argv[1]), indent=2))
