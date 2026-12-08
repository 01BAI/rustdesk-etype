# etype 定制命名空间

所有 etype 自有 Dart 代码放这里，避免与上游 `mobile/`、`common/widgets/` 大面积混写。

规划模块（尚未实现）：

- `input/`：整屏手势、切桌面、与上游触控语义的替换层
- `host_sidecar/`：与 Mac 侧车（DockSpaceSwitcher / TCP）通信
- `ui/`：快捷栏等浮层

上游文件里只保留 `ETYPE:BEGIN/END` 短挂钩，逻辑都进本目录。
