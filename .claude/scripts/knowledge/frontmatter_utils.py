#!/home/s8/Babel/.venv/bin/python
"""Small front-matter helpers for the local knowledge scripts.

This is intentionally dependency-free; the Babel venv does not need PyYAML for
basic metadata checks and catalog generation.
"""
from __future__ import annotations

from pathlib import Path
import re
from typing import Any

_FRONT = "---\n"


def split_frontmatter(text: str) -> tuple[dict[str, Any], str, bool]:
    if not text.startswith(_FRONT):
        return {}, text, False
    end = text.find("\n---\n", len(_FRONT))
    if end == -1:
        return {}, text, False
    raw = text[len(_FRONT):end]
    body = text[end + len("\n---\n"):]
    return parse_frontmatter(raw), body, True


def _parse_scalar(value: str) -> Any:
    value = value.strip()
    if not value:
        return ""
    if (value.startswith('"') and value.endswith('"')) or (value.startswith("'") and value.endswith("'")):
        return value[1:-1]
    if value.startswith("[") and value.endswith("]"):
        inner = value[1:-1].strip()
        if not inner:
            return []
        return [item.strip().strip('"\'') for item in inner.split(",") if item.strip()]
    if value.lower() in {"true", "false"}:
        return value.lower() == "true"
    return value


def parse_frontmatter(raw: str) -> dict[str, Any]:
    data: dict[str, Any] = {}
    current: str | None = None
    for line in raw.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if line.startswith("  - ") and current:
            data.setdefault(current, [])
            if not isinstance(data[current], list):
                existing = data[current]
                data[current] = [] if existing == "" else [existing]
            data[current].append(_parse_scalar(line[4:]))
            continue
        if ":" in line and not line.startswith(" "):
            key, value = line.split(":", 1)
            key = key.strip()
            data[key] = _parse_scalar(value)
            current = key
        elif current:
            data[current] = (str(data.get(current, "")) + "\n" + line).strip()
    return data


def first_heading(body: str) -> str | None:
    for line in body.splitlines():
        if line.startswith("# "):
            return line[2:].strip()
    return None


def headings(body: str, limit: int = 12) -> list[str]:
    found = []
    for line in body.splitlines():
        if re.match(r"^#{1,3}\s+", line):
            found.append(re.sub(r"^#{1,3}\s+", "", line).strip())
        if len(found) >= limit:
            break
    return found


def as_list(value: Any) -> list[str]:
    if value is None or value == "":
        return []
    if isinstance(value, list):
        return [str(v) for v in value if str(v)]
    return [str(value)]


def yaml_quote(value: str) -> str:
    escaped = value.replace('"', '\\"')
    return f'"{escaped}"'


def dump_simple_frontmatter(meta: dict[str, Any]) -> str:
    lines = ["---"]
    for key, value in meta.items():
        if isinstance(value, list):
            if len(value) <= 4 and all("\n" not in str(v) and ":" not in str(v) for v in value):
                inner = ", ".join(str(v) for v in value)
                lines.append(f"{key}: [{inner}]")
            else:
                lines.append(f"{key}:")
                for item in value:
                    lines.append(f"  - {yaml_quote(str(item))}")
        elif isinstance(value, bool):
            lines.append(f"{key}: {'true' if value else 'false'}")
        else:
            text = str(value)
            if any(ch in text for ch in [":", "#", "[", "]", "{", "}"]) or text.strip() != text:
                lines.append(f"{key}: {yaml_quote(text)}")
            else:
                lines.append(f"{key}: {text}")
    lines.append("---")
    return "\n".join(lines) + "\n\n"


def relpath(path: Path, root: Path) -> str:
    try:
        return str(path.relative_to(root))
    except ValueError:
        return str(path)
