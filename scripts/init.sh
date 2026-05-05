#!/usr/bin/env bash
# ─────────────────────────────────────────────
# init.sh  —  项目初始化（只需运行一次）
# 生成 repo_map.txt，创建目录结构
# 支持 C++ / JS 混合项目
# ─────────────────────────────────────────────
set -e

WORKFLOW_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT_ROOT="$(cd "$WORKFLOW_DIR/.." && pwd)"
REPO_MAP="$WORKFLOW_DIR/repo_map.txt"

echo "▶ Initializing AI Workflow for: $PROJECT_ROOT"
echo ""

# ── 1. 创建目录结构 ──────────────────────────
mkdir -p "$WORKFLOW_DIR"/{history,delivery,scripts}
echo "  ✓ Directory structure ready"

# ── 2. 检测工具 ──────────────────────────────
HAS_CTAGS=false
HAS_NODEJS=false

if command -v ctags &>/dev/null; then
  HAS_CTAGS=true
  echo "  ✓ ctags detected"
else
  echo "  ⚠  ctags not found. Install with: sudo apt-get install universal-ctags"
fi

if command -v node &>/dev/null; then
  HAS_NODEJS=true
fi

# ── 3. 生成 repo_map.txt ─────────────────────
echo ""
echo "▶ Generating repo_map.txt ..."

{
  echo "# repo_map.txt — 自动生成，勿手动编辑"
  echo "# 更新命令: bash .workflow/scripts/init.sh"
  echo "# 生成时间: $(date '+%Y-%m-%d %H:%M')"
  echo ""

  # ── C++ 部分 ──────────────────────────────
  CPP_FILES=$(find "$PROJECT_ROOT" \
    -not -path "*/.workflow/*" \
    -not -path "*/build/*" \
    -not -path "*/node_modules/*" \
    -not -path "*/.git/*" \
    \( -name "*.cpp" -o -name "*.cc" -o -name "*.cxx" -o -name "*.h" -o -name "*.hpp" \) \
    2>/dev/null | sort)

  CPP_COUNT=$(echo "$CPP_FILES" | grep -c . 2>/dev/null || echo 0)

  echo "## C++ ($CPP_COUNT files)"
  echo ""

  if $HAS_CTAGS && [ -n "$CPP_FILES" ]; then
    # 用 ctags 生成符号索引
    TMP_TAGS=$(mktemp)
    echo "$CPP_FILES" | xargs ctags --fields=+l+n --output-format=json 2>/dev/null > "$TMP_TAGS" || true

    CURRENT_FILE=""
    while IFS= read -r line; do
      file=$(echo "$line" | python3 -c "import sys,json; d=json.loads(sys.stdin.read()); print(d.get('path',''))" 2>/dev/null || true)
      name=$(echo "$line" | python3 -c "import sys,json; d=json.loads(sys.stdin.read()); print(d.get('name',''))" 2>/dev/null || true)
      kind=$(echo "$line" | python3 -c "import sys,json; d=json.loads(sys.stdin.read()); print(d.get('kind',''))" 2>/dev/null || true)
      line_num=$(echo "$line" | python3 -c "import sys,json; d=json.loads(sys.stdin.read()); print(d.get('line',''))" 2>/dev/null || true)

      [ -z "$file" ] && continue

      # 相对路径
      rel_file="${file#$PROJECT_ROOT/}"

      if [ "$rel_file" != "$CURRENT_FILE" ]; then
        CURRENT_FILE="$rel_file"
        echo "$rel_file"
      fi

      case "$kind" in
        class|struct)    echo "  class $name  L:$line_num" ;;
        function|method) echo "  def   $name  L:$line_num" ;;
        member)          echo "  var   $name  L:$line_num" ;;
      esac
    done < "$TMP_TAGS"
    rm -f "$TMP_TAGS"

  else
    # ctags 不可用时，用 grep 做简化版
    echo "$CPP_FILES" | while read -r f; do
      rel="${f#$PROJECT_ROOT/}"
      echo "$rel"
      # 提取类名
      grep -n "^class \|^struct " "$f" 2>/dev/null | \
        sed 's/:.*//' | while read -r ln; do
          name=$(sed -n "${ln}p" "$f" | grep -oP '(?<=class |struct )\w+')
          echo "  class $name  L:$ln"
        done
      # 提取函数签名（顶层，非缩进）
      grep -n "^[a-zA-Z].*(" "$f" 2>/dev/null | \
        grep -v "^\s*//\|^\s*\*\|#include\|#define" | \
        head -20 | sed 's/:.*//' | while read -r ln; do
          sig=$(sed -n "${ln}p" "$f" | cut -c1-60)
          echo "  def   $sig  L:$ln"
        done
      echo ""
    done
  fi

  # ── JS / TS 部分 ─────────────────────────
  JS_FILES=$(find "$PROJECT_ROOT" \
    -not -path "*/.workflow/*" \
    -not -path "*/node_modules/*" \
    -not -path "*/.git/*" \
    -not -path "*/dist/*" \
    -not -path "*/build/*" \
    \( -name "*.js" -o -name "*.ts" -o -name "*.jsx" -o -name "*.tsx" \) \
    2>/dev/null | sort)

  JS_COUNT=$(echo "$JS_FILES" | grep -c . 2>/dev/null || echo 0)

  echo ""
  echo "## JavaScript/TypeScript ($JS_COUNT files)"
  echo ""

  echo "$JS_FILES" | while read -r f; do
    [ -z "$f" ] && continue
    rel="${f#$PROJECT_ROOT/}"
    echo "$rel"
    # 提取 export function / class / const
    grep -n "^export \|^class \|^function \|^const [A-Z]" "$f" 2>/dev/null | \
      head -15 | while IFS=: read -r ln rest; do
        sig=$(echo "$rest" | cut -c1-60 | sed 's/{.*//' | xargs)
        echo "  $sig  L:$ln"
      done
    echo ""
  done

  # ── 文件统计 ────────────────────────────
  echo ""
  echo "## Summary"
  echo "  C++ files  : $CPP_COUNT"
  echo "  JS/TS files: $JS_COUNT"
  echo "  Generated  : $(date '+%Y-%m-%d %H:%M')"

} > "$REPO_MAP"

echo "  ✓ repo_map.txt generated → $REPO_MAP"

# ── 4. 设置 git hook（commit 后自动刷新 repo_map）──
GIT_DIR="$PROJECT_ROOT/.git"
if [ -d "$GIT_DIR" ]; then
  HOOK="$GIT_DIR/hooks/post-commit"
  cat > "$HOOK" <<'HOOK_SCRIPT'
#!/usr/bin/env bash
# 自动刷新 repo_map（由 ai-workflow 安装）
if [ -f ".workflow/scripts/init.sh" ]; then
  bash .workflow/scripts/init.sh --quiet 2>/dev/null &
fi
HOOK_SCRIPT
  chmod +x "$HOOK"
  echo "  ✓ git post-commit hook installed (auto-refresh repo_map)"
fi

echo ""
echo "✅ Init complete!"
echo ""
echo "Next steps:"
echo "  1. Edit .workflow/task_spec.md  → fill in your project requirements"
echo "  2. bash .workflow/scripts/start.sh  → get context to paste into any AI agent"
