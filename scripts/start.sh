#!/usr/bin/env bash
# ─────────────────────────────────────────────
# start.sh  —  每次开启新 AI 对话前运行
# 把三个状态文件组装成 system prompt，
# 输出到终端（复制粘贴）或写入 CLAUDE.md
# ─────────────────────────────────────────────

WORKFLOW_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TASK_SPEC="$WORKFLOW_DIR/task_spec.md"
REPO_MAP="$WORKFLOW_DIR/repo_map.txt"
GUARD_LIST="$WORKFLOW_DIR/guard_list.json"

# ── 参数解析 ─────────────────────────────────
MODE="print"   # print | claude_md | file
OUTPUT_FILE=""

while [[ $# -gt 0 ]]; do
  case $1 in
    --claude-md)  MODE="claude_md" ;;
    --out)        MODE="file"; OUTPUT_FILE="$2"; shift ;;
    --task)       FILTER_TASK="$2"; shift ;;
    *) ;;
  esac
  shift
done

# ── 读取 guard_list 禁区描述 ─────────────────
GUARD_INJECT=""
if [ -f "$GUARD_LIST" ] && command -v python3 &>/dev/null; then
  GUARD_INJECT=$(python3 - <<'PY'
import json, sys, os
path = os.environ.get("GUARD_LIST", "")
try:
    with open(path) as f:
        data = json.load(f)
    inject = data.get("system_prompt_inject", "")
    zones = data.get("no_touch_zones", [])
    if zones and not inject:
        lines = ["以下代码已修复关键 bug，禁止修改其逻辑："]
        for z in zones:
            lines.append(f"  - {z['file']}:{z['symbol']} (L{z['lines']}, {z['bug_id']}): {z['reason']}")
        inject = "\n".join(lines)
    print(inject)
except Exception:
    pass
PY
  )
fi

# ── 提取当前 IP 任务 ─────────────────────────
CURRENT_TASK=$(grep -A5 "\[IP\]" "$TASK_SPEC" 2>/dev/null | head -6 || echo "（无进行中任务，请更新 task_spec.md）")

# ── 提取模块契约 §3 ──────────────────────────
MODULE_CONTRACT=$(awk '/^## §3/,/^## §[^3]/' "$TASK_SPEC" 2>/dev/null | head -30 || echo "")

# ── 组装 prompt ──────────────────────────────
PROMPT=$(cat <<PROMPT
## 代码库结构（repo map）
$(cat "$REPO_MAP" 2>/dev/null || echo "（repo_map.txt 未生成，请先运行 init.sh）")

---
## 当前任务
$(echo "$CURRENT_TASK")

---
## 模块边界契约
$(echo "$MODULE_CONTRACT")

---
## ⚠ 禁止修改区域（已修复 bug，擅自修改视为引入新 bug）
$([ -n "$GUARD_INJECT" ] && echo "$GUARD_INJECT" || echo "（暂无禁区记录）")

---
## 工作规范
- 每次修改用 SEARCH/REPLACE 格式输出，精确到行，禁止全文重写
- 修改前确认目标符号存在于 repo map 中
- 如需修改禁区附近代码，必须先说明理由并等待确认
- 每完成一个任务，输出：TASK_DONE: <task_id>
PROMPT
)

# ── 输出 ─────────────────────────────────────
case $MODE in
  print)
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "  复制以下内容，粘贴到 AI Agent 对话框首条消息"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""
    echo "$PROMPT"
    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    # 尝试自动复制到剪贴板
    if command -v xclip &>/dev/null; then
      echo "$PROMPT" | xclip -selection clipboard
      echo "✓ 已自动复制到剪贴板 (xclip)"
    elif command -v xsel &>/dev/null; then
      echo "$PROMPT" | xsel --clipboard --input
      echo "✓ 已自动复制到剪贴板 (xsel)"
    fi
    ;;

  claude_md)
    # Claude Code 模式：写入项目根目录 CLAUDE.md
    PROJECT_ROOT="$(cd "$WORKFLOW_DIR/.." && pwd)"
    OUTPUT="$PROJECT_ROOT/CLAUDE.md"
    echo "$PROMPT" > "$OUTPUT"
    echo "✓ Written to $OUTPUT (Claude Code will auto-read this)"
    ;;

  file)
    echo "$PROMPT" > "$OUTPUT_FILE"
    echo "✓ Written to $OUTPUT_FILE"
    ;;
esac
