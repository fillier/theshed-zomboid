#!/bin/bash
# write_sandbox.sh — Generate SandboxVars.lua from the PZ v6 template and PZ_SBX_* env vars
#
# PZ expects the full SandboxVars.lua structure with VERSION = 6 inside the
# SandboxVars table. Writing only a partial table causes the server to
# overwrite the file with defaults on startup, so we start from the complete
# template (sandbox_defaults.lua) and apply any PZ_SBX_* overrides on top.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE_FILE="${SCRIPT_DIR}/sandbox_defaults.lua"
SERVER_NAME="${SERVER_NAME:-zomboid}"
SANDBOX_FILE="/data/Server/${SERVER_NAME}_SandboxVars.lua"

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] [write_sandbox] $*"; }

if [ ! -f "${TEMPLATE_FILE}" ]; then
    log "ERROR: template not found: ${TEMPLATE_FILE}"
    exit 1
fi

log "Writing ${SANDBOX_FILE}..."

mkdir -p "$(dirname "${SANDBOX_FILE}")"

python3 - "${TEMPLATE_FILE}" "${SANDBOX_FILE}" <<'PY'
import os
import re
import sys

template_path, output_path = sys.argv[1], sys.argv[2]

with open(template_path, "r", encoding="utf-8") as fh:
    lines = fh.readlines()

section_re = re.compile(r'^\s*([A-Za-z0-9_]+)\s*=\s*\{\s*$')
close_re = re.compile(r'^\s*\},\s*$')
assign_re = re.compile(r'^([ \t]*)([A-Za-z0-9_]+)[ \t]*=[ \t]*(.*?)[ \t]*(,?)([ \t]*(?:--.*)?)$')

path = []
entries = {}  # full path tuple -> line index
duplicates = {}

for idx, line in enumerate(lines):
    stripped = line.strip()
    if not stripped or stripped.startswith("--"):
        continue
    m = section_re.match(line)
    if m:
        name = m.group(1)
        if name != "SandboxVars":
            path.append(name)
        continue
    if close_re.match(line):
        if path:
            path.pop()
        continue
    m = assign_re.match(line)
    if m and not m.group(3).startswith("{"):
        key = m.group(2)
        full = tuple(path + [key])
        entries[full] = idx
        duplicates.setdefault(key, []).append(full)

def format_value(existing, value):
    existing = existing.strip()
    if existing.startswith('"'):
        escaped = value.replace("\\", "\\\\").replace('"', '\\"')
        return f'"{escaped}"'
    low = value.lower()
    if low in ("true", "false"):
        return low
    if re.fullmatch(r'-?[0-9]+(?:\.[0-9]+)?', value):
        return value
    escaped = value.replace("\\", "\\\\").replace('"', '\\"')
    return f'"{escaped}"'

updated = {}
for var, value in os.environ.items():
    if not var.startswith("PZ_SBX_"):
        continue
    key = var[len("PZ_SBX_"):]
    candidates = duplicates.get(key, [])

    if not candidates:
        print(f"WARNING: ignoring unknown sandbox key {var}", file=sys.stderr)
        continue

    if len(candidates) > 1:
        # Prefer top-level when a key exists both at top-level and nested
        top = [p for p in candidates if len(p) == 1]
        target = top[0] if top else candidates[0]
    else:
        target = candidates[0]

    idx = entries[target]
    m = assign_re.match(lines[idx])
    indent, name, old_val, comma, trailing = m.groups()
    new_val = format_value(old_val, value)
    lines[idx] = f"{indent}{name} = {new_val}{comma}{trailing}\n"
    updated[target] = value

with open(output_path, "w", encoding="utf-8") as fh:
    fh.writelines(lines)
PY

log "Done — ${SANDBOX_FILE}"
