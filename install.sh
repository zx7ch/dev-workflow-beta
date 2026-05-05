#!/usr/bin/env bash
# ─────────────────────────────────────────────
# AI Workflow Installer
# Usage: curl -sSL https://raw.githubusercontent.com/yourname/ai-workflow/main/install.sh | bash
# ─────────────────────────────────────────────
set -e

WORKFLOW_DIR=".workflow"
REPO_URL="https://github.com/yourname/ai-workflow"

echo "▶ Installing AI Workflow into ${WORKFLOW_DIR}/ ..."

# 检测是否已安装
if [ -d "$WORKFLOW_DIR" ]; then
  echo "⚠  .workflow/ already exists. Updating scripts only (state files preserved)."
  rm -rf "$WORKFLOW_DIR/scripts"
else
  mkdir -p "$WORKFLOW_DIR"/{scripts,templates,history,delivery}
fi

# 下载脚本文件
SCRIPTS="init.sh start.sh update_guard.sh snapshot.sh"
for s in $SCRIPTS; do
  curl -sSL "${REPO_URL}/raw/main/scripts/${s}" -o "$WORKFLOW_DIR/scripts/${s}"
  chmod +x "$WORKFLOW_DIR/scripts/${s}"
done

# 下载模板文件（只在首次安装时创建，不覆盖已有状态）
for tpl in task_spec.md guard_list.json; do
  if [ ! -f "$WORKFLOW_DIR/$tpl" ]; then
    curl -sSL "${REPO_URL}/raw/main/templates/${tpl}.tpl" -o "$WORKFLOW_DIR/$tpl"
    echo "  ✓ Created $WORKFLOW_DIR/$tpl"
  else
    echo "  · Skipped $tpl (already exists, state preserved)"
  fi
done

echo ""
echo "✅ Done! Next step:"
echo "   bash .workflow/scripts/init.sh"
