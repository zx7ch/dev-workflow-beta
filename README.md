# AI Workflow

跨 Agent 产品可移植的 PR 开发工作流。解决三个核心问题：
- **Context 截断**：repo_map 把 C++/JS 代码库压缩为符号索引
- **Bugfix 被覆盖**：guard_list 把已修复 bug 注入每次对话的禁区
- **状态在对话里丢失**：task_spec 是跨对话的唯一真相源

## 安装

```bash
# 在你的项目根目录下运行
curl -sSL https://raw.githubusercontent.com/yourname/ai-workflow/main/install.sh | bash
bash .workflow/scripts/init.sh
```

Ubuntu 依赖（可选，有则更好）：
```bash
sudo apt-get install universal-ctags python3 xclip
```

## 目录结构

```
.workflow/
├── task_spec.md        ← 需求 + 任务列表 + bugfix 记录（手动维护）
├── repo_map.txt        ← 代码库符号索引（自动生成）
├── guard_list.json     ← bugfix 保护区（脚本维护）
├── history/            ← 自动快照，记录演进过程
├── delivery/           ← 手动里程碑快照
└── scripts/
    ├── init.sh         ← 初始化 / 刷新 repo_map
    ├── start.sh        ← 组装 system prompt
    ├── update_guard.sh ← bugfix 完成后更新保护记录
    └── snapshot.sh     ← 交付里程碑快照
```

## 日常使用

### 开始一个新任务

```bash
# 1. 更新 task_spec.md §1 §2（描述当前需求和任务）
# 2. 组装 context，复制到 AI Agent
bash .workflow/scripts/start.sh
# → 输出会自动复制到剪贴板（需要 xclip）

# Claude Code 用户：写入 CLAUDE.md，自动读取
bash .workflow/scripts/start.sh --claude-md
```

### 修复一个 Bug 后

```bash
bash .workflow/scripts/update_guard.sh \
  --bug-id BUG-02 \
  --file "src/search/tokenizer.cpp" \
  --symbol "Tokenizer::lock_acquire" \
  --lines "78-95" \
  --reason "修复并发 race condition，禁止修改锁逻辑"
```

### 交付一个版本

```bash
bash .workflow/scripts/snapshot.sh --version v1.2 --note "搜索缓存功能交付"
# → 保存到 .workflow/delivery/v1.2/
```

### 方案变动时

只修改 `task_spec.md` 的 **§1 §2**，并在变更日志里记录原因。
**§4 和 guard_list.json 不动** —— 这是防止 bugfix 被覆盖的关键。

## 兼容的 AI Agent 产品

| 产品 | 使用方式 |
|------|---------|
| Claude Code | `start.sh --claude-md` 写入 CLAUDE.md |
| Cursor | 粘贴到 `.cursorrules` 或对话首条消息 |
| Windsurf | 粘贴到对话首条消息 |
| Copilot Chat | 粘贴到对话首条消息 |
| 自建 API | `--out prompt.txt` 输出到文件，读取注入 system prompt |

## 适用项目类型

- ✅ C++ 项目（使用 ctags 解析）
- ✅ JavaScript / TypeScript 项目
- ✅ C++ + JS 混合项目
- ✅ 其他语言（grep 模式降级，无需额外安装）
