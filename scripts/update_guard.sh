#!/usr/bin/env bash
# ─────────────────────────────────────────────
# update_guard.sh  —  bugfix 完成后运行
# 1. 把修复记录写入 guard_list.json
# 2. 快照当前 task_spec.md 到 history/
# 3. 在 repo_map.txt 中标注 ⚠ no_touch
#
# 用法:
#   bash .workflow/scripts/update_guard.sh \
#     --bug-id BUG-02 \
#     --file "src/tokenizer.cpp" \
#     --symbol "Tokenizer::lock_acquire" \
#     --lines "78-95" \
#     --reason "修复并发 race condition"
# ─────────────────────────────────────────────
set -e

WORKFLOW_DIR="$(cd "$(dirname "$0")/.." && pwd)"
GUARD_LIST="$WORKFLOW_DIR/guard_list.json"
TASK_SPEC="$WORKFLOW_DIR/task_spec.md"
HISTORY_DIR="$WORKFLOW_DIR/history"
REPO_MAP="$WORKFLOW_DIR/repo_map.txt"

# ── 参数解析 ─────────────────────────────────
BUG_ID="" FILE="" SYMBOL="" LINES="" REASON=""

while [[ $# -gt 0 ]]; do
  case $1 in
    --bug-id)  BUG_ID="$2";  shift ;;
    --file)    FILE="$2";    shift ;;
    --symbol)  SYMBOL="$2";  shift ;;
    --lines)   LINES="$2";   shift ;;
    --reason)  REASON="$2";  shift ;;
    *) echo "Unknown arg: $1"; exit 1 ;;
  esac
  shift
done

# 必填检查
if [ -z "$BUG_ID" ] || [ -z "$FILE" ] || [ -z "$SYMBOL" ]; then
  echo "Usage: update_guard.sh --bug-id BUG-02 --file src/foo.cpp --symbol MyClass::myFunc [--lines 78-95] [--reason '...']"
  exit 1
fi

COMMIT=$(git -C "$WORKFLOW_DIR/.." rev-parse --short HEAD 2>/dev/null || echo "no-git")
DATE=$(date '+%Y-%m-%d')
TIMESTAMP=$(date '+%Y-%m-%d_%H%M')

echo "▶ Recording bugfix: $BUG_ID"

# ── 1. 更新 guard_list.json ──────────────────
python3 - <<PY
import json, os

path = "$GUARD_LIST"
try:
    with open(path) as f:
        data = json.load(f)
except Exception:
    data = {"no_touch_zones": []}

zones = data.setdefault("no_touch_zones", [])

# 检查是否已存在
existing = [z for z in zones if z.get("bug_id") == "$BUG_ID"]
if existing:
    print(f"  · {\"$BUG_ID\"} already in guard_list, updating...")
    zones = [z for z in zones if z.get("bug_id") != "$BUG_ID"]

zones.append({
    "bug_id":     "$BUG_ID",
    "file":       "$FILE",
    "symbol":     "$SYMBOL",
    "lines":      "$LINES",
    "reason":     "$REASON",
    "fixed_in":   "$COMMIT",
    "date":       "$DATE"
})

data["no_touch_zones"] = zones

# 重新生成 system_prompt_inject
lines = ["以下代码已修复关键 bug，禁止修改其逻辑："]
for z in zones:
    line = f"  - {z['file']}:{z['symbol']}"
    if z.get('lines'): line += f" (L{z['lines']})"
    line += f", {z['bug_id']}: {z['reason']}"
    lines.append(line)
data["system_prompt_inject"] = "\n".join(lines)

with open(path, "w") as f:
    json.dump(data, f, indent=2, ensure_ascii=False)

print(f"  ✓ guard_list.json updated ({len(zones)} protected zones)")
PY

# ── 2. 在 task_spec.md §4 中追加记录 ─────────
if ! grep -q "$BUG_ID" "$TASK_SPEC" 2>/dev/null; then
  # 找到 §4 表格末尾追加
  python3 - <<PY
with open("$TASK_SPEC", "r") as f:
    content = f.read()

new_row = f"| $BUG_ID | $REASON | $COMMIT | {\"$FILE\"}:{\"$SYMBOL\"} | OPEN |"

if "§4" in content:
    # 在最后一个表格行后追加
    lines = content.split("\n")
    last_table_line = -1
    for i, l in enumerate(lines):
        if l.startswith("|") and "§4" not in lines[max(0,i-20):i]:
            pass
        if "§4" in "".join(lines[max(0,i-5):i]) and l.startswith("|"):
            last_table_line = i
    if last_table_line >= 0:
        lines.insert(last_table_line + 1, new_row)
        content = "\n".join(lines)
else:
    content += f"""

## §4 遗留 bugfix 记录
| bug_id | 描述 | fixed_commit | no_touch | 状态 |
|--------|------|-------------|---------|------|
{new_row}
"""

with open("$TASK_SPEC", "w") as f:
    f.write(content)
print("  ✓ task_spec.md §4 updated")
PY
fi

# ── 3. 在 repo_map.txt 中标注 ─────────────────
if [ -f "$REPO_MAP" ] && [ -n "$SYMBOL" ]; then
  # 找到符号所在行，追加 ⚠ 标注
  SYMBOL_SHORT=$(echo "$SYMBOL" | sed 's/.*:://')
  sed -i "s|\(.*${SYMBOL_SHORT}.*L:[0-9]*\)$|\1  ⚠ no_touch $BUG_ID|" "$REPO_MAP" 2>/dev/null || true
  echo "  ✓ repo_map.txt annotated"
fi

# ── 4. 快照 task_spec.md 到 history/ ─────────
mkdir -p "$HISTORY_DIR"
SNAPSHOT="$HISTORY_DIR/${TIMESTAMP}_${BUG_ID}_task_spec.md"
cp "$TASK_SPEC" "$SNAPSHOT"
echo "  ✓ Snapshot saved → history/${TIMESTAMP}_${BUG_ID}_task_spec.md"

echo ""
echo "✅ Guard updated. Run start.sh to refresh your session context."
