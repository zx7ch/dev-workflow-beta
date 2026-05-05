#!/usr/bin/env bash
# ─────────────────────────────────────────────
# snapshot.sh  —  手动快照，记录交付里程碑
# 把当前所有状态文件打包到 delivery/<version>/
#
# 用法:
#   bash .workflow/scripts/snapshot.sh --version v1.2 --note "搜索缓存功能交付"
# ─────────────────────────────────────────────
set -e

WORKFLOW_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DELIVERY_DIR="$WORKFLOW_DIR/delivery"
HISTORY_DIR="$WORKFLOW_DIR/history"
TIMESTAMP=$(date '+%Y-%m-%d_%H%M')

VERSION=""
NOTE=""

while [[ $# -gt 0 ]]; do
  case $1 in
    --version) VERSION="$2"; shift ;;
    --note)    NOTE="$2";    shift ;;
    *) ;;
  esac
  shift
done

VERSION="${VERSION:-$TIMESTAMP}"
DEST="$DELIVERY_DIR/$VERSION"

mkdir -p "$DEST"
mkdir -p "$HISTORY_DIR"

echo "▶ Creating delivery snapshot: $VERSION"

# 复制状态文件
cp "$WORKFLOW_DIR/task_spec.md"   "$DEST/task_spec.md"
cp "$WORKFLOW_DIR/guard_list.json" "$DEST/guard_list.json"
[ -f "$WORKFLOW_DIR/repo_map.txt" ] && cp "$WORKFLOW_DIR/repo_map.txt" "$DEST/repo_map.txt"

# 写交付说明
COMMIT=$(git -C "$WORKFLOW_DIR/.." rev-parse --short HEAD 2>/dev/null || echo "no-git")
cat > "$DEST/DELIVERY.md" <<DOC
# Delivery Snapshot: $VERSION

- **Date**: $(date '+%Y-%m-%d %H:%M')
- **Commit**: $COMMIT
- **Note**: ${NOTE:-（无备注）}

## Files
- task_spec.md   — 需求与任务状态快照
- guard_list.json — bugfix 保护记录
- repo_map.txt   — 代码库符号索引

## Protected Zones at Delivery
$(python3 -c "
import json
try:
    d = open('$DEST/guard_list.json').read()
    zones = json.loads(d).get('no_touch_zones', [])
    for z in zones:
        print(f\"  - {z['bug_id']}: {z['file']}:{z['symbol']} — {z['reason']}\")
except:
    print('  （无）')
" 2>/dev/null)
DOC

# 同时存一份到 history/
cp "$WORKFLOW_DIR/task_spec.md" "$HISTORY_DIR/${TIMESTAMP}_${VERSION}_task_spec.md"

echo "  ✓ Snapshot saved → delivery/$VERSION/"
echo "  ✓ History copy   → history/${TIMESTAMP}_${VERSION}_task_spec.md"
echo ""
echo "delivery/$VERSION/ 目录内容："
ls -lh "$DEST"
