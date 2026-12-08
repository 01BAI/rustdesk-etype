# RustDesk 客户端业务地图（etype 改造基线）

- 仓库：`/Volumes/LOU/dev/rustdesk-etype`（GitHub：`01BAI/rustdesk-etype`）
- `origin` → fork；`upstream` → `rustdesk/rustdesk`
- 文档基线提交：`e221ce369`（`1.5.4-15-ge221ce369`，已与当时 `upstream/master` 对齐）
- 目标读者：以后改 iPad/移动端手势、输入、浮层时，先查这里再动刀

> 本文是**控制端（主控）**地图。iOS/iPad 不做被控端。

---

## 1. 一句话架构

```text
Flutter UI (flutter/)  --flutter_rust_bridge-->  Rust lib (src/, feature=flutter)
        |                                              |
   触摸/键盘/会话页                               连接/打洞/中继/编解码/会话 IO
        |                                              |
   CustomPaint 软渲染画面 <----- EventToUI/RGBA ------ FlutterHandler
```

- **Rust**：协议、会话、音视频、配置、被控端（桌面/Android）
- **Flutter**：所有可见 UI；移动端走 `flutter/lib/mobile/*`
- **旧 Sciter UI**（`src/ui/`）：桌面非 Flutter 构建才用，**改造时忽略，勿删**（删了跟版必炸）

iPad = `isIOS && !isDesktop` → 走 mobile 单窗口 `gFFI`，不走 desktop 多窗口。

---

## 2. 顶层目录

| 路径 | 角色 |
|--|--|
| `src/` | Rust 核心 |
| `libs/hbb_common` | **submodule**：protobuf、配置、tcp/udp |
| `libs/scrap` | 采集/编解码 |
| `libs/enigo` | 被控端键鼠注入（桌面） |
| `libs/virtual_display` | Windows 虚拟显示 |
| `flutter/` | Flutter 工程（含 ios/android/…） |
| `build.py` / `.github/workflows/flutter-build.yml` | 构建入口；**CI workflow 是最准的构建说明书** |

### `src/` 关键文件

| 文件 | 角色 |
|--|--|
| `flutter_ffi.rs` | 暴露给 Dart 的 API（`session_*` / `main_*`） |
| `flutter.rs` | `FlutterHandler`：Rust→Dart 事件、视频回调、sessions 表 |
| `ui_session_interface.rs` | `Session<T>`：键鼠/触摸发送、`io_loop` |
| `client.rs` | 连接、打洞/中继、音视频 handler |
| `client/io_loop.rs` | 会话收发主循环 |
| `keyboard.rs` | 桌面键盘模式；**移动端几乎不用** |
| `server/*` | 被控端（iOS 不编译） |
| `virtual_display_manager.rs` / `privacy_mode/` | 虚拟屏、隐私模式（对 Windows 对端发开关） |

---

## 3. Flutter 结构（改造主战场）

| 路径 | 角色 |
|--|--|
| `lib/main.dart` | 入口；移动端 `runMobileApp()` |
| `lib/common.dart` | 平台判断、主题、全局工具 |
| `lib/consts.dart` | 选项名（含 `touch-mode`）、键码表 |
| `lib/models/model.dart` | `FFI`/`FfiModel`/`ImageModel`/`CanvasModel`/`CursorModel` |
| `lib/models/input_model.dart` | 输入语义 API → `bind.session*` |
| `lib/mobile/pages/remote_page.dart` | **远程会话页（最核心 UI）** |
| `lib/mobile/pages/connection_page.dart` | ID 输入、最近/收藏 |
| `lib/mobile/pages/home_page.dart` | Tab；iOS 仅连接+设置 |
| `lib/mobile/widgets/gesture_help.dart` | 触摸/鼠标模式说明与切换 |
| `lib/mobile/widgets/floating_mouse*.dart` | 上游新增：悬浮鼠标 |
| `lib/common/widgets/remote_input.dart` | **触摸手势 → 动作映射** |
| `lib/common/widgets/gestures.dart` | 自定义 GestureRecognizer |
| `lib/common/widgets/toolbar.dart` | 会话工具栏动作集合 |
| `lib/common/widgets/keyboard_shortcuts/` | 会话快捷键（偏桌面/新能力） |
| `lib/desktop/*` | 桌面 UI；iPad 不用但**不要删** |

### `remote_page.dart` 画面栈（下→上）

1. `ImagePaint`（远程帧，`CustomPaint` 软渲染）
2. 质量监视器
3. 软键盘辅助条 / KeyHelpTools
4. 隐藏 `TextFormField`（IME 差分输入）
5. `CursorPaint`
6. （可插入）etype 自定义浮层 / 整屏手势层

触摸时外层包 `RawTouchGestureDetectorRegion`；外接物理鼠标时切到 pointer 路径。

---

## 4. 输入链路（端到端）

### 4.1 手指触摸

```text
gestures.dart 识别
  → remote_input.dart::makeGestures() 映射
    → CursorModel / CanvasModel / InputModel
      → bind.sessionSendMouse / sessionSendPointer / sessionInputKey
        → flutter_ffi.rs → Session::send_mouse / …
          → protobuf MouseEvent / KeyEvent / PointerDeviceEvent
            → 对端
```

**现有模式（上游默认，改造时可整体替换）：**

- **触摸模式**：点哪光标到哪；长按≈右键；单指拖=拖拽
- **鼠标模式**：手指当触控板相对移动；双指点=右键
- 双指缩放/平移：多数情况只改**本地画布**（移动端）
- 三指竖滑：滚轮（对 Android 对端会关）

### 4.2 键盘

- 硬件键：`InputModel.handleKeyEvent` → 移动端 **legacy** 模式（注释写明未开 map）
- 软键盘：隐藏 TextField 差分；iOS 有单独 composing 处理
- iOS 上 `sessionHandleFlutterKeyEvent` 在 Rust 侧是空实现

### 4.3 改造时建议当作“稳定下层 API”的符号

优先调用、少改内部：

- `InputModel`：`tap` / `tapDown` / `tapUp` / `sendMouse` / `scroll` / `moveMouse` / `inputKey`
- `CursorModel.move` / `updatePan`
- `CanvasModel.updateScale` / `panX` / `panY`
- 新能力优先 **新增 FFI 函数**，不要改已有签名（改签名要重生 bridge）

---

## 5. 连接 / 会话生命周期

1. `connection_page` → `RemotePage` → `FFI.start`
2. `sessionAddSync` 建 `Session<FlutterHandler>` → 入全局 sessions 表
3. `sessionStart` 开 `io_loop` + 音视频线程
4. `Client::_start`：直连 IP 或 rendezvous 打洞；失败则 relay
5. 登录 Hash / 2FA → `peer_info`
6. 事件经 `FlutterHandler` → Dart `FfiModel` 分发
7. 断开：`sessionClose` + Model dispose

**iOS 限制：** `lan` / `discover` / 被控注册等模块不编译；无局域网自动发现实现。

---

## 6. 视频渲染（iPad）

- 解码在 Rust；移动端 `on_rgba_soft_render`
- Dart `getRgba` → `ImageModel` → `CustomPaint`
- **iPad 不走桌面 GPU texture 路径**；上一帧未取走可丢帧
- 光标图像单独 `CursorPaint`

---

## 7. 用户功能清单（知有再决定删/留）

| 功能 | 主要位置 | iPad |
|--|--|--|
| 远程桌面视听 + 键鼠触 | remote_page / input / client | ✅ |
| 文件传输 | `file_model` / `file_manager_page` | ✅ |
| 文本聊天 | `chat_model` / overlay | ✅ |
| 语音通话 | chat/audio 相关 | ❌ 偏 Android |
| 录屏 | `RecordingModel` | ❌ iOS 直接 return |
| 多显示器/分辨率 | toolbar / session_switch_display | ✅ |
| Windows 虚拟显示开关 | `virtual_display*` / toolbar | ✅（对端 Win） |
| 隐私模式 | `privacy_mode` / toolbar | ✅（发开关） |
| 通讯录/账号/2FA | `ab_model` / `hbbs_http` / auth | ✅ |
| 自定义 ID/中继服务器 | settings / `custom_server` | ✅ |
| 端口转发 | `port_forward` / desktop UI | ❌ 移动未编 |
| 摄像头查看 / 终端 | `view_camera_page` / `terminal_page` | 上游已有页面 |
| 被控端 | `server_page` / android services | ❌ iOS 无 |
| 插件 | `plugin/` | 桌面 |

etype 改造原则：**默认保留连通/会话/渲染；输入手势层可整段替换；不要为“清理”大删 desktop/server 代码。**

---

## 8. 改造挂钩点（按冲突成本）

### 优先（新增文件）

- `flutter/lib/etype/**`（建议自建命名空间，放整屏手势、切桌面、快捷栏）
- 新 `GestureRecognizer`、新浮层 Widget

### 可接受的最小侵入挂钩（必须打标）

- `remote_input.dart::makeGestures()`：一行分发给 etype handler
- `remote_page.dart` 的 `Stack`：插入 etype 层
- 所有侵入点用注释包裹：

```dart
// ETYPE:BEGIN gesture-dispatch
...
// ETYPE:END gesture-dispatch
```

### 高冲突（尽量别动）

- `gestures.dart` 内部、`InputModel` 坐标换算核心、`CursorModel.updatePan` 细节
- 软键盘 IME 大段逻辑（上游持续重构）
- 已有 `flutter_ffi` 函数签名、`libs/hbb_common` submodule
- 为“好看”删除 Sciter/desktop/server 代码

### 切桌面跟手（etype 特有）

RustDesk 协议只有鼠标/键盘/通用 touch pointer，**没有 macOS Dock Space 跟手注入**。  
需要：

- iPad 客户端识别手势后，走 **侧信道** 到 Mac 上的 etype 助手（复用 `DockSpaceSwitcher`），或
- 把注入并进 RustDesk macOS **被控端**（第二阶段）

---

## 9. iOS 构建入口（摘要）

详见 CI：`.github/workflows/flutter-build.yml`

1. `flutter_rust_bridge_codegen`（`src/flutter_ffi.rs` → Dart/C header）
2. `flutter/ios_arm64.sh`：`cargo build --features flutter,hwcodec --target aarch64-apple-ios --lib`
3. Xcode 链接 `target/aarch64-apple-ios/release/liblibrustdesk.a`
4. `flutter build ipa`

数据点：`Info.plist` 里 `TARGETED_DEVICE_FAMILY=1,2`（iPhone+iPad），间接输入事件已开（外接鼠标）。

---

## 10. 与 e-type 工程的关系

| e-type 已有 | 映射到本 fork |
|--|--|
| `TrackpadView` 双指切桌面 | 将重做于 `flutter/lib/etype/` 整屏手势 |
| `DockSpaceSwitcher` | 暂留 Mac 侧车；客户端只发 delta |
| Sunshine/GameStream | **不在本 fork 范围**（场景3已降优先级） |
| TCP `18732` 协议 | 可作为切桌面侧信道，直至并进被控端 |

同步策略见同目录：`2026-12-08-upstream-sync-strategy.md`。
