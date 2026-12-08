# 上游跟版策略（etype fork）

目标：官方更新后，**能快速吸收与我们有关的改进**（渲染、连接、会话、安全修复），同时让我们的手势/输入改造 **少冲突、可定位、可回滚**。

---

## 1. 原则（比具体命令更重要）

1. **Upstream 永远可丢弃重拉；etype 改动必须可枚举**  
   我们的每一处意图都要落在「新文件」或「带 ETYPE 标记的短挂钩」里。
2. **改行为，不改骨架**  
   连接/打洞/编解码/会话生命周期尽量 0 改动；替换的是触摸语义层。
3. **合并优于长期 rebase**  
   共享 fork 用 `merge upstream`；个人试错分支可 rebase。
4. **先升基线，再堆功能**  
   本仓库已从旧 `1.3.x` 点对齐到 `1.5.4+` 的 `upstream/master`。以后定制都基于新基线。
5. **跟的是“发布标签 + 必要 master 修补”，不是每天盲追**  
   默认跟 `1.x.y` release tag；安全/崩溃热修再点 cherry-pick。

---

## 2. 分支模型

| 分支 | 含义 | 谁动 |
|--|--|--|
| `upstream-mirror` | 始终快进到 `upstream/master` 或选定 tag | 同步脚本 |
| `master` / `etype` | 我们的产品分支 = mirror + etype 提交 | 日常开发 |
| `etype/gesture-*` 等 | 功能分支 | 短命，合进 `etype` 后删 |
| `sync/upstream-YYYYMMDD` | 某次跟版的集成分支 | 跟版时用 |

远程：

- `origin` = `01BAI/rustdesk-etype`
- `upstream` = `rustdesk/rustdesk`

建议再加：

```bash
git remote add upstream https://github.com/rustdesk/rustdesk.git  # 已有
```

标签约定：

- `etype-baseline-<upstream-tag>`：某次成功跟版后的起点快照  
  例：`etype-baseline-1.5.4`

---

## 3. 代码放置规则（决定跟版痛苦程度）

### 3.1 允许的改动形态

| 形态 | 例子 | 跟版成本 |
|--|--|--|
| **A. 纯新增目录** | `flutter/lib/etype/**`、`scripts/etype/**`、`docs/etype/**` | 极低 |
| **B. 单行/数行挂钩** | `remote_page` Stack 插入一层；`makeGestures` 先问 etype | 低（可自动定位） |
| **C. 复制后改名的上游文件** | `etype_remote_input.dart` 从 upstream 拷贝再改 | 中（要人工 diff 上游原文件） |
| **D. 大段改写上游文件** | 直接重写 `remote_input.dart` 一半 | **高，禁止作为默认** |

### 3.2 挂钩标记（强制）

所有对上游文件的修改必须成对标记：

```dart
// ETYPE:BEGIN <short-id>
...
// ETYPE:END <short-id>
```

Rust 同理用 `// ETYPE:BEGIN` / `// ETYPE:END`。

并维护清单：`docs/etype/HOOKS.md`（short-id、文件、目的、引入提交）。

### 3.3 推荐的手势改造形状

```text
upstream remote_page / remote_input
    └── 仅保留：ETYPE 分发钩子
            └── flutter/lib/etype/input/...
                    ├── gesture_region.dart   // 整屏手势（可完全替换上游语义）
                    ├── space_swipe.dart      // 切桌面
                    └── host_sidecar.dart     // TCP → Mac DockSpaceSwitcher
```

这样上游怎么改默认 touchMode，都与我们无关——我们在钩子处直接接管。

---

## 4. 标准跟版流程（可脚本化）

### 4.1 例行（建议每 1–2 个上游 release，或每月）

```bash
# 0. 工作区干净
git checkout etype   # 或 master
git status

# 1. 更新上游镜像分支
git fetch upstream --tags
git checkout upstream-mirror
git reset --hard upstream/master   # 或：git reset --hard 1.5.5

# 2. 开同步集成分支
git checkout -b sync/upstream-$(date +%Y%m%d) etype
git merge upstream-mirror

# 3. 若冲突：只允许出现在 HOOKS 清单内的文件
#    其它文件冲突 = 我们违规改深了，优先回退违规改动再合并

# 4. 跑检查
./scripts/etype/check_hooks.sh      # 校验 ETYPE 标记成对、HOOKS.md 覆盖
# 再按 CI 子集编 iOS/Android（能编多少编多少）

# 5. 记录
# 更新 docs/etype/SYNC_LOG.md
# 打 tag: etype-baseline-<tag>

# 6. 合回
git checkout etype
git merge --no-ff sync/upstream-YYYYMMDD
git push origin etype upstream-mirror
```

### 4.2 热修（上游修了连接/崩溃，我们立刻要）

```bash
git fetch upstream
git checkout etype
git cherry-pick <upstream-commit>
# 冲突同上：优先保钩子，功能逻辑取上游
```

### 4.3 上游大改了我们挂钩的文件

不要在冲突里肉搏整文件。按序：

1. 取出上游新版文件  
2. 重新打入 `ETYPE:BEGIN/END` 短钩（通常几行）  
3. 若钩子语义变了（例如 `makeGestures` API 变），只改 `flutter/lib/etype/**` 适配层  

这比“合并 500 行手势逻辑”便宜一个数量级。

---

## 5. 自动化（最低限度也要有）

放到 `scripts/etype/`（建议后续实现，本策略先定契约）：

| 脚本 | 作用 |
|--|--|
| `check_hooks.sh` | 扫描 `ETYPE:BEGIN/END` 成对；与 `HOOKS.md` 一致 |
| `list_delta_from_baseline.sh` | `git diff etype-baseline-x...HEAD` 且排除 `flutter/lib/etype`、`docs/etype`，列出“碰了上游哪些文件” |
| `sync_upstream.sh` | 封装 fetch + merge 到 `sync/*` 分支 |
| `conflict_guard.sh` | merge 后若冲突文件 ∉ HOOKS 白名单 → 非 0 退出 |

可选 CI（GitHub Actions）：

- 每周：`upstream-mirror` fast-forward；对 `etype` 做 dry-merge，把冲突文件列表发通知  
- 这样**官方一更新你就能知道疼点在哪**，不必等到要发版才发现

---

## 6. 子模块 `libs/hbb_common`

- **禁止在 submodule 里直接改业务**（跟版双仓库地狱）
- 若必须改协议：走上游 PR，或在主仓做适配层；不要静默改 submodule commit 却不记录

跟版时：

```bash
git submodule update --init --recursive
```

并在 `SYNC_LOG.md` 记下 `hbb_common` SHA。

---

## 7. “我们想要的上游更新”如何筛选

不是所有 upstream commit 都值得立刻合。按与 etype 的相关性分级：

| 优先级 | 类型 | 动作 |
|--|--|--|
| P0 | 安全、连接/中继崩溃、会话断开、iOS 编译修复 | 尽快 cherry-pick 或跟 release |
| P1 | 移动端输入/IME、remote_page、渲染丢帧、外接键鼠 | 跟版时重点回归 |
| P2 | 桌面 UI、插件、被控端 Android、Sciter | 随 merge 进来即可，不专门回归 |
| P3 | 文档/翻译/与我们无关的企业功能 | 忽略冲突成本外的关注 |

跟版后**最小回归清单（iPad）**：

1. 能连上自建或官方服务器到 Mac  
2. 画面可见、延迟可接受  
3. etype 整屏手势：切桌面跟手仍可用  
4. 常用点击/拖拽/滚动仍符合我们定义的手势表  
5. 软键盘还能输入中文（IME）

---

## 8. 反模式（明确禁止）

- 长期不跟上游，堆 6 个月私有提交再一次性 merge  
- 为“清理”删除 `desktop/`、`src/ui/`、`server/` 大目录  
- 改 `flutter_rust_bridge` 生成物并提交却不改输入源  
- 在无 ETYPE 标记的情况下大面积格式化上游文件  
- 把 Mac `DockSpaceSwitcher` 逻辑临时贴进随机 upstream 文件且不记录 HOOKS  

---

## 9. 成功标准

一套跟版算成功，当且仅当：

1. `list_delta_from_baseline` 显示：**上游文件 diff 行数很少**，且均可映射到 HOOKS  
2. `flutter/lib/etype/**` 承载绝大部分行为差异  
3. 合并一个新 upstream tag 的人工时间以**小时计**，不是以天计  
4. iPad 最小回归清单通过  

若某次功能迫使你修改大量 upstream 文件才能做完——先停，重新设计成钩子 + etype 模块。

---

## 10. 近期落地顺序（与产品对齐）

1. 保持本仓库与 `upstream` 同步（已完成基线对齐）  
2. 建空 `flutter/lib/etype/` + `HOOKS.md` + `SYNC_LOG.md` + hook 检查脚本  
3. 实现最小挂钩：远程页接入 etype 手势层（可先 no-op）  
4. 再实现整屏切桌面 → Mac 侧车 `DockSpaceSwitcher`  
5. 第一次故意跟一个上游小版本，走通同步剧本并写进 `SYNC_LOG.md`
