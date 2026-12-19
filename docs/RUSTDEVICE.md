# RustDevice 客户端实现说明

本说明对应 `rustdevice/` 项目。上游为 RustDesk 1.5.5；`libs/hbb_common` 已补齐到 1.5.5 对应的提交。界面品牌、窗口标题、Android 应用名、Windows 文件描述、桌面入口等已改为 RustDevice。

> 界面文字仍使用 RustDesk 的翻译表作为键；Rust 的 `translate_locale` 会在应用名为 RustDevice 时把显示文本里的 “RustDesk” 替换为 “RustDevice”，因此不需要逐个翻译语言文件。

> 生产客户端中，主窗口仍只改动 RustDesk 标签栏下方的设备/会话列表区域：气泡分支、原三种视图中的方形通道按钮，以及原视图顶部的“当前设备”行。远控窗口保留 RustDesk 原界面，但标签栏增加了 RustDevice 屏幕/声音入口；远程桌面会话默认汇总到标签窗口，新远控窗口默认隐藏。`tools/rustdevice_bubble_preview` 除了模拟这些外壳，还增加了远控中心、多屏选择器、声音管理器、DeepSeek Harness 入口和平板外壳；标签式远控窗口、隐藏窗口、当前设备入口、空 hub 占位、跨会话屏幕/声音管理、远端源开关和“单击其他设备打开临时远控”已接入生产 Flutter；真实登录/授权流程编排、平板远控中心仍在后续阶段；21122 中枢与 DSH Web 中继已实现并在真实 DSH 上验证，客户端已能从 `/api/dsh` 自动检测 agent：桌面从气泡用浏览器打开中转页，手机/平板用 WebView 顶部滑入 DSH 页面并从底部上滑返回；委派控制的发送/接收、连线与会话生命周期（`started`/`ended`/断开通知）已接入。

## 文件地图

| 文件 | 作用 |
| --- | --- |
| `src/rustdevice/mod.rs` | RustDevice 协调层入口、媒体模式、待用模式表、会话模式表、音频增益导出 |
| `src/rustdevice/audio_volume.rs` | 每会话原子增益句柄与音频缩放逻辑、独立单元测试 |
| `src/rustdevice/audio_output.rs` | 本机音频输出枚举、首选蓝牙输出、蓝牙名称识别 |
| `src/flutter_ffi.rs` | 新增 RustDevice FFI（媒体模式、本机信息、音频输出、蓝牙设置等） |
| `src/flutter.rs` | `session_add` 消耗媒体模式并设置登录选项；会话移除时清理模式 |
| `src/ui_session_interface.rs` | 屏幕传输守卫、运行时切换媒体模式 |
| `src/client.rs` | 音频输出流使用首选端点（Linux 走 PulseAudio，其他平台走 cpal） |
| `flutter/packages/rustdevice_bubble/` | 独立可复用的气泡画布、连线路由、Agent/电源交互与仅声音面板 Flutter 包 |
| `flutter/lib/common/widgets/rustdevice_bubble_terminal.dart` | RustDesk Peer 到气泡视图的适配、连接、蓝牙交互；单击当前设备打开/创建远控中心，单击其他设备建立不入线的临时会话，卫星点击切换远端源；拖拽拓扑暂限定“远端 → 本机” |
| `flutter/lib/common/widgets/rustdevice_original_view.dart` | 原三种视图的方形屏幕/声音按钮与原视图“当前设备”行 |
| `flutter/lib/utils/rustdevice_original_connection.dart` | 原视图拖动/点击连接协调、本机会话识别与 link store |
| `flutter/lib/utils/rustdevice_bluetooth_dialog.dart` | 气泡/原视图共用的蓝牙切换确认、权限与输出选择 |
| `flutter/lib/utils/rustdevice_link_store.dart` | 跨视图保存的连线状态、会话轮询和源通道移除 |
| `flutter/lib/utils/rustdevice_bluetooth.dart` | 蓝牙权限、端点准备、系统设置入口 |
| `flutter/lib/utils/rustdevice_session_mode.dart` | 运行中切换媒体模式 |
| `flutter/lib/utils/rustdevice_audio_volume.dart` | 把 0–100 的每会话音量写入 Rust 增益句柄并同步本地 FFI 模型 |
| `flutter/lib/utils/rustdevice_dsh.dart` | 轮询 21122 中枢 `/api/dsh`、维护带 DSH 的设备集合、构造中转 URL |
| `flutter/lib/utils/rustdevice_dsh_config.dart` | 纯函数：从 ID/中转服务器推导中枢地址、归一化 URL、构造 `/dsh/<id>/` 中转 URI |
| `flutter/lib/utils/rustdevice_agent.dart` | 21122 客户端代理：`role=client` WebSocket、执行 `control_request`、发送 `POST /api/control`、维护委派连线 |
| `flutter/lib/utils/rustdevice_agent_config.dart` | 纯函数：代理 WebSocket URL、控制模式映射、委派请求体 |
| `flutter/lib/utils/rustdevice_delegated_links.dart` | 纯状态：协调方委派连线的 started/ended/failed/重连恢复/墓碑与源通道移除 |
| `flutter/test/rustdevice_dsh_config_test.dart` / `rustdevice_agent_config_test.dart` / `rustdevice_delegated_links_test.dart` | 中枢地址/中转 URI、代理 URL/模式/请求体与委派连线生命周期/恢复单元测试（共 16 个） |
| `flutter/lib/mobile/widgets/rustdevice_dsh_sheet.dart` | 手机/平板的 WebView DSH 页面：顶部滑入、底部上滑条/关闭按钮返回、错误重试与浏览器兜底 |
| `flutter/tool/rustdevice_agent_smoke.dart` | 手动代理冒烟：真实 Dart WebSocket 连接中枢、接收委派请求并回报结果 |
| `flutter/lib/common/widgets/rustdevice_remote_overlay.dart` | 仅声音模式下的 RustDevice 面板，已接入实时音量滑块 |
| `flutter/lib/desktop/widgets/remote_toolbar.dart` | RustDesk 远端工具栏；在显示切换控件旁加入每会话声音管理菜单 |
| `flutter/lib/desktop/widgets/rustdevice_remote_hub_controls.dart` | 标签式远控窗口的跨会话屏幕选择器（A1/A2/B1）与跨标签声音管理器 |
| `flutter/lib/utils/multi_window_manager.dart` | 远程会话默认进入标签式远控窗口（原设置可关闭）；新建远控窗口默认隐藏；创建空远控中心窗口、聚焦 hub、按 peer 激活标签 |
| `flutter/lib/common/widgets/peers_view.dart` | 设备列表新增 bubble 分支 |
| `flutter/lib/common/widgets/peer_tab_page.dart` / `peer_card.dart` | 视图类型、默认气泡视图、视图菜单 |
| `flutter/lib/desktop/pages/remote_tab_page.dart` / `remote_page.dart` / `mobile/pages/remote_page.dart` | 标签式远控中心（空中心占位、标签栏 hub 控件）、仅声音会话全屏面板与“开启桌面” |
| `flutter/android/.../MainActivity.kt` / `AndroidManifest.xml` | Android 蓝牙权限与 A2DP 检查通道 |
| `tools/rustdevice_bubble_preview/` | 独立 Web 预览应用（不依赖 Rust 核心）；桌面/平板外壳、远控窗口、多屏选择器、声音管理器、DSH 模拟页 |
| `tools/rustdevice_bubble_preview/lib/remote_hub.dart` | 最新远控窗口预览：工具栏、`A1/A2/B1/C1` 屏幕选择、声音管理器、无屏幕占位、临时管理标记 |
| `tools/rustdevice_bubble_preview/lib/dsh_page.dart` | DeepSeek Harness 预览页与平板端从上滑入 / 上滑返回的 sheet |
| `tools/rustdevice_bubble_preview/lib/preview_models.dart` | 预览的屏幕与声音串流数据结构 |
| `flutter/packages/rustdevice_bubble/test/` | 布局、交互、连线路由组件测试 |

## 最新一轮：远控中心与 DeepSeek Harness（预览）

这一轮的目标是把当前设备变成远控中心，并把多设备屏幕、声音串流和 Harness 入口集中在一个远控窗口中。预览仍负责完整的模拟体验；生产客户端已经接入标签式远控窗口、隐藏窗口、当前设备入口、空中心/无屏幕占位、跨会话屏幕和声音控制、远端源开关和单击远端设备的临时会话入口。以下未特别标注“生产已接入”的内容仍以预览为准。

- **点击当前设备打开远控中心**：主窗口中的当前设备大气泡通过 `onDeviceTap` 回调打开远控窗口；没有屏幕连接时画布居中显示 应用 logo 和 `当前暂无屏幕连接`，不再自动弹出远控窗口。
- **当前设备单击其他设备**：打开该设备的临时管理预览；预览只建立临时展示，不向设备列表添加连线，窗口顶部显示“临时预览”并标注“不显示连线”。
- **多设备屏幕选择器**：标签按 `字母 + 屏幕序号` 命名（设备 A 有 `A1`、`A2`，设备 B 有 `B1`，演示数据另外包含只有声音连接、用于展示占位的 `C1`）。选择器位于远控工具栏，旁边显示连接状态圆点，可切换不同设备的屏幕。
- **声音管理器**：位于屏幕选择器旁，显示当前有多少条声音串流；展开后可对每条串流单独拖动音量。数据层会在建立 / 删除连线时重新计算串流列表。
- **屏幕与声音的连接方向**：发送方作为拖动源，接收方作为落点；当前设备可以拖到其他设备表示共享自身屏幕 / 声音，任意两台远端设备也可以互相连接。生产适配器暂时只放行“远端 → 本机”。
- **连接后的列表动画**：通过设备码新增设备时，大气泡从上方进入，卫星随后从无到有增长；连接线稍后补上，不自动打开远控窗口。普通加载的已存在设备不播放入场动画。
- **卫星开关**：单击卫星会关闭对应设备的屏幕或声音源，卫星变灰并覆盖斜杠；预览还会从该设备的发送通道中移除已经建立的对应连线。
- **Agent / DSH 入口**：设备模型新增 `agentAvailable` 标记；有标记的设备显示 agent 小气泡。桌面端点击后用新浏览器标签页打开中转页；平板端在应用内从顶部滑入 DSH 页面，页面底部显示“从底部上滑返回设备列表”，上滑后关闭。页面顶部显示 `Relay :21122`。
- **长按电源菜单**：长按大气泡显示关机 / 重启两个白色小气泡；包内只渲染宿主实际提供的动作（单动作居中）。预览中关机将设备置离线并移除相关连线，重启会短暂离线再恢复；生产侧已接入重启：先显示对应远控窗口，再通过远控窗口事件在对应标签中弹出原有重启确认框并调用 `sessionRestartRemoteDevice`，要求远端为 Linux/Windows/Mac OS 且未禁用 restart 权限、且当前已有连接；RustDesk 1.5.5 协议没有远程关机消息，生产侧点击关机给出明确提示而不是静默无响应。
- **桌面 / 平板外壳**：桌面模式保留左侧桌面信息、顶部控制远程桌面卡片与标签栏；平板模式增加系统状态栏、设备码大输入卡、底部“连接 / 聊天消息 / 共享屏幕 / 设置”导航。远控窗口在桌面为独立窗口外壳，在平板为全屏；两者都显示同一套屏幕选择器与声音管理器。

### 生产接入缺口

| 预览能力 | 生产侧现状 |
| --- | --- |
| 远控窗口不自动弹出、当前设备单击打开 | 新远控窗口已默认隐藏，当前设备入口、空中心窗口和空占位已接入；隐藏窗口需要登录时主窗口会提示，但仍需点击当前设备才能看到远控 UI |
| 跨设备屏幕选择器 | 远程会话已统一进入隐藏的标签式远控窗口，并按设备列出 `A1/A2/B1`；无标签或仅音频标签显示无屏幕占位，从选择器选屏幕会同时开启屏幕 |
| 逐串流音量 | 已新增 Rust 每会话原子增益、FFI、仅声音面板滑块、桌面工具栏菜单和标签式远控窗口的跨标签声音管理器；完整 Rust 客户端编译仍受依赖网络阻塞；平板远控中心仍未完成 |
| 任意两台远端设备连接、当前设备对外共享 | 生产气泡拖拽已支持任意在线设备对：拖到本机仍由本机直接控制，拖到其他设备/从当前设备拖出改为通过 21122 中枢委派，由目标客户端发起连接；委派连线随 started/ended/断开通知更新；移动端目标在应用 UI 可用时自动打开控制页（纯后台不可用），中枢重启后的会话持久化与多跳会话管理未实现 |
| 临时管理预览 | 气泡视图单击其他设备会创建不入线的临时会话并打开/激活对应标签；预览中的“管理该设备连接”仍不是生产能力 |
| DSH 自动检测与 21122 中转 | 21122 中枢、`rustdevice-dsh-bridge` 与 DSH Web 中继已实现并在真实 DSH 上验证；RustDevice 客户端已实现 `/api/dsh` 自动检测、设置卡、agent 气泡（桌面浏览器、手机/平板 WebView 内嵌滑入页）以及 `control_request` 消费与委派连线；手机真机已验证 WebView 内嵌 DSH 页面、顶部返回与底部上滑手势 |

### 预览中如何触发

- 当前设备单击：远控中心；其他设备单击：临时管理预览。
- 长按：电源菜单（生产仅重启，关机给出协议不支持提示；预览两者都可模拟）。
- 单击 A / C 的 agent 小气泡：桌面打开新标签页；平板滑入 DSH。
- 顶部设备输入框在平板端预填 `100100107`，点击箭头会新增 Windows 笔记本；桌面端输入为空时点击也可使用首个演示设备。
- 切到 `?view=remote`、`?screen=C1`、`?sound=1` 等参数可直接进入指定预览状态，完整参数见预览工具 README。

## 媒体模式

媒体模式使用三位定义中的低两位，和 Dart 端 `RustDeviceMediaMode` 一致：

| 位 | 含义 |
| --- | --- |
| `1` | 屏幕 |
| `2` | 声音 |
| `3` | 屏幕 + 声音 |

核心 API：

```rust
pub struct MediaMode(u8);
set_pending_mode(id, bits)
take_pending_mode(id) -> Option<MediaMode>
register_session_mode(session_id, mode)
session_media_mode(session_id)
update_session_media_mode(session_id, bits)
```

登录主流程：

1. `connect(context, id, rustDeviceMediaMode: mode)` 在调用 `bind.mainHandleRelayId` 规范化 ID 后调用 `mainRustdeviceSetMediaMode`；
2. 新窗口的 `session_add` 消耗对应 ID 的待用模式；
3. 如果模式不含声音，设置内存中的 `disable_audio.v = true`，登录请求会携带 `disable_audio = Yes`，服务端不订阅声音；含声音时显式关闭该禁用状态；
4. 模式写入会话表和 `rustdevice_screen_enabled` 守卫：
   - `capture_displays`、`switch_display`、`refresh_video` 在不含屏幕的模式下直接返回；
   - 因此仅声音会话不会请求任何视频订阅，服务端也不会开始推流；
5. Flutter 在 `sessionAddSync` 之后通过 `sessionRustdeviceMediaMode` 读取模式；仅声音模式下设置 `waitForFirstImage = false`，展示 `RustDeviceAudioPanel`，避免出现“等待首帧”的黑屏/弹窗；
6. 仅声音面板的“开启桌面”调用 `sessionRustdeviceSetMediaMode(sessionId, both)`，由 Rust 发送采集请求，无需重连。

切回仅声音时，`capture_displays` 先取消订阅，再更新守卫状态。运行时切换也会同步音频开关 `disable-audio`。

### 注意

- 声音/屏幕的“禁用”针对的是**传输通道**；工具栏已有的“静音”是针对已传输声音的本地选项，两者不是同一个概念。静音不改变媒体模式。
- 初始化时为了不破坏普通连接，只有在气泡视图显式传入模式时才会覆盖 `disable_audio`。

## FFI 对照

| Rust 函数 | Dart（代码生成） | 同步？ | 说明 |
| --- | --- | --- | --- |
| `main_rustdevice_set_media_mode(id, mode)` | `mainRustdeviceSetMediaMode` | 否 | 为下一个登录准备模式 |
| `main_rustdevice_clear_media_mode(id)` | `mainRustdeviceClearMediaMode` | 否 | 清除待用模式 |
| `main_rustdevice_local_info()` | `mainRustdeviceLocalInfo` | 是 | 返回本机 id/主机名/platform JSON；气泡标题显示本地化的“当前设备”，主机名进入悬浮提示 |
| `session_rustdevice_media_mode(session_id)` | `sessionRustdeviceMediaMode` | 是 | 读取会话模式 |
| `session_rustdevice_set_media_mode(session_id, mode)` | `sessionRustdeviceSetMediaMode` | 否 | 不重连切换模式 |
| `session_rustdevice_audio_volume(session_id)` | `sessionRustdeviceAudioVolume` | 是 | 读取该会话的播放增益（0.0..=1.0） |
| `session_rustdevice_set_audio_volume(session_id, volume)` | `sessionRustdeviceSetAudioVolume` | 否 | 调整该会话播放增益，不影响其他声音会话 |
| `main_rustdevice_prepare_bluetooth_audio()` | `mainRustdevicePrepareBluetoothAudio` | 否 | 自动匹配蓝牙端点，返回 JSON（`ok/device/outputs`） |
| `main_rustdevice_set_audio_output(name)` | `mainRustdeviceSetAudioOutput` | 否 | 手动指定输出 |
| `main_rustdevice_clear_audio_output()` | `mainRustdeviceClearAudioOutput` | 否 | 清除首选输出 |
| `main_rustdevice_open_bluetooth_settings()` | `mainRustdeviceOpenBluetoothSettings` | 否 | 打开系统蓝牙设置 |

Web 构建的 `flutter/lib/web/bridge.dart` 已手写同名桩函数，保持 Web 端可编译；Web 端不启用这些高级模式，返回“两者”/失败，保持经典 RustDesk/WebRTC 行为。

## 气泡画布

`rustdevice_bubble` 包不依赖 RustDesk 的应用模型，输入仅是 `BubbleDevice` 和 `BubbleLink`。

### 布局

- `BubbleVisualSpec.forSize` 根据画布尺寸计算主圆半径、卫星半径、占位半径；主圆半径限制在 38–60 之间；
- `BubbleLayout.compute` 先放当前设备（锚点，位于中心），再对每台设备使用 40 个随机候选点，选择离已放置点最远的一个（Mitchell best-candidate），最后经过 18 轮轻微排斥迭代；
- 结果由设备 ID 确定性生成；设备过多时按“当前设备 → 已连接 → 在线 → 其他”的优先级选出 `capacityFor(size)` 个，但**入选设备仍按数据顺序绘制**，因此增加连线或改变在线状态不会让已有气泡突然换位；其余设备通过“还有 N 台”按钮切回列表；
- 当前设备始终优先保留；当前气泡的可见标题是本地化的“当前设备”，`main_rustdevice_local_info` 返回的主机名保留在悬浮提示中，不占用大圆文字区；
- 可见气泡的位置由 `BubblePhysics` 持有，`BubbleLayout.compute` 只在首次布局、设备集合变化、画布尺寸变化或拖动结束后提供均匀的整理目标：
  - 拖动时用弹簧牵引目标指针（刚度 210、阻尼 25），气泡会先加速再跟随，松手时保留当前速度；
  - 松手后由水阻（2.3/s）逐渐减速，并可继续滑行一段距离；
  - 边缘是软边界：越界部分由边界弹簧（刚度 44）拉回，越界时附加阻尼，不做硬性 clamp；
  - 相邻气泡按最小间距（`footprintRadius × 2 × 0.92`）互相排斥，先靠近时平滑施力，面对面速度被阻尼；
  - 自由气泡由整理弹簧（刚度 3.2）缓慢拉向均匀布局目标，叠加很小的确定性水流扰动；
  - 匀速积分采用 1/120s 子步，视图用 Ticker 驱动；当速度 < 3px/s 且距目标 < 2.2px 时停止 Ticker，交互/尺寸/设备变化时再唤醒；
  - 新设备从目标位置上方 `1.8 × extent` 处被弹簧缓慢带入，卫星继续延迟生长；
  - 上方静态拖动提示已删除，仅保留拖动过程中的底部目标提示；
- 两个卫星按钮的圆心位于主圆边缘，但角度按设备 `id + platform` 的散列确定性随机分布在约 -15°..195° 弧段（覆盖下方、左侧和右侧），并保证两按钮夹角在 60°..140° 之间。这样不同设备不会出现完全相同的卫星布局；该弧段同时避开顶部“本机”和蓝牙/在线角标，文字区也留在主圆安全范围内。

### 交互

| 手势 | 结果 |
| --- | --- |
| 拖动设备大圆到另一设备 | 建立“屏幕 + 声音”连接；拖动源是受控/发送方，落点是控制/接收方；松手后拖动源回到原位 |
| 拖动设备大圆到空白处 | 大气泡带弹簧加速度跟随指针；松手后按当前速度继续飘动并被水阻缓慢停下，其余气泡会避让；随后所有气泡缓慢漂到间距均匀的整理布局 |
| 拖动屏幕卫星到另一设备 | 仅屏幕连接 |
| 拖动声音卫星到另一设备 | 仅声音连接 |
| 单击屏幕/声音卫星 | 切换该设备是否对外提供该源（回调 `onToggleSource`）；关闭后卫星变灰并加斜杠 |
| 单击大圆 | 回调 `onDeviceTap`；预览中当前设备打开远控中心，其他设备打开临时管理预览 |
| 长按大圆 | 弹出白色关机 / 重启小气泡；只有在宿主提供 `onShutdown` 或 `onRestart` 时才显示 |
| 单击 agent 小气泡 | 回调 `onAgentTap`；预览中桌面打开新浏览器标签页，平板滑入 DSH 页面 |
| 拖动悬停到合法目标 | 目标显示高亮外环，底部提示将建立的通道 |
| 拖动悬停到不可连接目标 | 显示不可连接提示，不提交连接 |
| 视图菜单 | 保留大卡片 / 小卡片 / 列表，并保留气泡选项；气泡为默认视图 |

- 包本身允许任意两台在线且不同的设备连接（可通过 `canConnect` 收窄）；生产适配器已支持拖到当前设备（本机直接控制）与拖到其他设备/从当前设备拖出（经 21122 中枢委派）；
- 大圆入场和卫星生长使用延迟缩放动画；卫星连接成功后，源卫星短暂缩小淡出，再从原设备位置重新长出；
- 卫星拖拽被禁用时，点击 / 拖动不会建立连接，且提示不可用；
- 当前设备的声音卫星在同时存在多条声音连接时显示 `×N` 徽标；
- 设备靠近状态由局域网发现列表提供；节点右上角的蓝牙角标表示“近距离/蓝牙已启用”；
- 开始拖拽时有触觉反馈（移动端）。

### 连线

- 连线的数据方向：`BubbleLink.fromId` 是受控/发送方，`toId` 是控制/接收方；`<` 箭头沿连线由源指向接收方；
- 每条连线先由两个大气泡**中心**定义一条二次贝塞尔弧线，再在两端裁剪到气泡边缘（半径 + 2.5px）。控制点只取弦的**向下法线**，因此允许向下弯折、禁止向上弯折；垂直连线取稳定的水平侧向弧度；弧高（中点到弦的距离）限制在 **16–40px**，不会出现夸张大弧；
- 不再使用避障 visibility graph、中间折点或随机方向的弧线；气泡自由移动时弧线实时跟随，允许穿过其他气泡区域（绘制在气泡图层下方）；
- 单路屏幕线使用纯色淡蓝（深色模式为更深蓝），单路声音线使用纯色淡紫（深色模式为更深紫）；**只有“屏幕 + 声音”双通道使用蓝→紫渐变**，避免单路连线出现奇怪的多段渐变；
- 连线先画淡彩外辉光，再画 **1.8px 统一淡灰色包裹**，最后画核心；不再画源端圆点或终点箭头，只保留沿连线移动的 `<` 箭头；
- `<` 箭头使用偏白的淡灰色（`#B8C3D1`），尺寸（长 4.6、半展 1.8、笔宽 1.6）完全收在 5.2px 线宽内；外圈和箭头在白色背景下也可辨认，同时不会形成过重的深灰描边；
- 新增连线会有 760ms 的从源端到目标端的生长动画；气泡位置由物理引擎连续更新，已有连线随气泡连续移动，不会瞬间跳位；
- 在当前数据中增加连线不会改变已有气泡的显示顺序；自由移动会按新位置重排，但不会因为建立连线而跳位；
- 有连接时，生产侧 `RustDeviceLinkStore` 每 2 秒查询一次 `peerGetSessionsCount`，确认会话仍存在；会话消失后移除连线。

### 颜色

- 颜色种子仍使用 RustDesk 卡片相同的 `id + platform` 散列；
- 调色板从参考图采样 12 个色相：暖黄 44、砖红 0、叶绿 118、天蓝 199、深蓝 214、紫 265、品红 321、玫瑰 337、橙 17、青 171、橄榄 82、奶油 38；种子色相收敛到最近的一个；
- 浅色模式采用清晰但柔和的淡彩（S 0.72 / L 0.84），保证在白色画布上能看出每个设备的色相而不过分浓重；深色模式自动切换为同色相的更深搭配（S 0.48 / L 0.42）；填充接近不透明，渐变、辉光与文字色按明暗分别生成；
- **统一偏白淡灰边缘**：大气泡、小卫星、电源菜单小气泡和连线包裹统一使用 `BubblePalette.edgeColor`（`#DDE3EB`，亮度偏白以融入白色界面）；离线设备使用同色但更低透明度，离线填充也调整到更浅的灰色（L 0.87）；
- 屏幕/声音/agent 卫星与连线也使用同一套明暗语义：浅色模式为清晰淡彩（屏幕 `#ABD9FF`、声音 `#D8C7FF`、agent `#B4EFE8`），深色模式为更深的天蓝/紫/青；浅色模式卫星图标使用深海军蓝，深色模式使用白色；
- 离线设备使用中性灰填充、统一的淡灰边框和透明辉光，文字也降为弱化色，和在线设备明显区分；
- 两侧卫星都有渐变、淡灰边框、深色/浅色图标与光晕；
- 气泡画布不绘制自己的渐变/星点/背景，完全透明，直接显示 RustDesk 当前主题底色；
- 连线根据当前明暗主题调整亮度；声音管理器面板和远控窗口在预览中固定使用深色画布。


## 原设备视图（大卡片 / 小卡片 / 列表）

视图菜单保留原生大卡片、小卡片、列表三种视图，并保留气泡选项；`peerCardUiType` 初始值为 `PeerUiType.bubble`，因此新的气泡视图是默认视图。原有三个视图在列表区域内做了以下修改：

- `peer_card.dart` 在网格卡片底部和行式卡片右侧动作区加入方形屏幕、声音按钮；按钮由 `rustdevice_original_view.dart` 的 `RustDeviceSquareChannelButton` 提供。
- 每张远端卡片的方形按钮支持：
  - 点击：调用 `RustDeviceOriginalConnection.connectRemote` 并以对应媒体模式启动会话；
  - 拖动：`Draggable<RustDevicePeerDrag>` 携带远端 id、类型和启动回调；
  - 原始设备卡片点击仍是 RustDesk 原来的“桌面 + 声音”连接。
- 原视图顶部增加 `RustDeviceCurrentDeviceBar`。原三种视图没有本机节点，而拖动连接需要本机端点，所以该行承担：
  - 显示当前设备的平台图标与 ID；
  - 自身两个方形按钮可拖到远端卡片；
  - 作为 `DragTarget` 接收远端方形按钮的拖放。
- `peers_view.dart` 将每张远端卡片包在 `DragTarget<RustDevicePeerDrag>` 中：本机拖动到远端卡片为合法，远端拖到远端或拖回本机自身会显示“只能在本机与其他设备之间建立连接”的提示。
- 方形通道按钮的点击和所有拖动都走 `RustDeviceOriginalConnection`：它补充本机 ID、局域网近距离检测、仅声音时的蓝牙请求、link store 记录，并在启动会话前用 `peerGetSessionsCount` 检测已有会话以避免重复连接。
- **原视图按本次要求不绘制连线**：link store 仅用于记录与清理；`CustomPainter` 连线只在气泡视图创建。由方形按钮/拖动建立的连接在 link store 中有记录，切换到气泡视图时会按这些记录显示连线；原有卡片点击路径仍保持 RustDesk 行为。
- 批量选择模式下会隐藏方形按钮，避免按钮点击/拖动与勾选操作冲突。
- 独立 Web 预览工具本轮增加了远控中心、多屏选择器、声音管理器、DSH 页面与桌面/平板外壳；它仍不渲染这三种原视图。

## 仅声音面板

`flutter/packages/rustdevice_bubble/lib/src/sound_panel.dart`：

- 使用当前主题的纯色表面，不绘制渐变、星点或自己的背景；
- 简洁显示声波图标、“仅声音传输”、远端设备名称/ID/platform；
- “开启桌面”按钮调用会话的运行时媒体模式切换；
- 提示多台设备声音可以同时播放；
- 新增每会话音量滑块：读取 `FFI.rustDeviceAudioVolumeNotifier`，拖动时通过 `applyRustDeviceAudioVolume` 调用新的 Rust FFI；滑块值为可选的，旧的嵌入式调用不传 `volume` 时面板保持原样；
- 由远端页面通过 `ValueListenableBuilder<int>` 监听 `FFI.rustDeviceMediaModeNotifier`；仅 `RustDeviceMediaMode.isAudioOnly(mode)` 时覆盖远端画面。它不是主窗口界面，只在用户明确选择仅声音登录时出现。

> 当前生产侧已接入隐藏远控窗口、无屏幕占位和跨标签/每会话音量控制；旧的 `RustDeviceAudioPanel` 仍用于尚未迁移的原有仅声音会话路径，并在仅音频标签的遮挡层下继续维持音频与会话状态。

## 远控中心入口与空 hub 窗口

- 气泡视图单击当前设备气泡，或经典视图单击“当前设备”行的名称/图标，会调用 `showRemoteHub`：有远控窗口时显示/聚焦，否则创建空的标签式远控窗口；拆分标签或关闭标签聚合后可能存在多个隐藏远控窗口，此时显示所有有会话内容的窗口，空 hub 在其他会话存在时跳过；
- 空窗口由 `newRemoteDesktopHub` 创建，参数没有初始 peer；`ConnectionTabPage` 在没有标签时显示 应用 logo 和“当前暂无屏幕连接”，不创建任何会话；
- 远程桌面会话默认进入标签式远控窗口；本地“在新标签页中打开连接”选项现在默认开启，仍可在设置中关闭，关闭后恢复独立窗口模式；新的 RemoteDesktop 窗口不会被隐藏窗口复用，单个标签仍可从标签菜单拆成独立窗口，逐显示器的“在新窗口打开”路径也保留；
- `ConnectionTabPage` 的标签选中回调在初始 peer 为空时也会安装，因此后来加入 hub 的标签能够更新当前会话和窗口标题；
- 无标签或选中标签只有声音时，页面在标签栏下显示 应用 logo 与“当前暂无屏幕连接”；仅音频标签的远程页面仍挂在遮挡层下，静音/音量/音频线程不受影响。从屏幕选择器选择显示器会先调用 `applyRustDeviceMediaMode` 开启该会话的屏幕（保留声音），再切换到目标显示器；
- 单击其他设备设备气泡时，如果该 peer 没有会话，会调用一次 `connect` 建立临时会话，并只使用该设备当前启用的源通道；该会话不写入 `RustDeviceLinkStore`，因此气泡图不会出现新连线，但远控窗口/标签会正常存在直到关闭；
- 新远控窗口以隐藏状态启动：`newRemoteDesktop` 把 `rustdevice_hidden` 传给远端引擎，`runMultiWindow` 跳过最终显示，macOS 的初始微任务显示也会跳过，标签加入隐藏窗口时不调用 `windowOnTop`；当前设备点击 `showRemoteHub` 才会显示/聚焦；
- 外部 URI 连接是例外：`handleUriLink` 在 `newRemoteDesktop` 后调用 `showRemoteHub(peerId: id)`，因为它是明确的打开请求；普通应用内连接仍保持隐藏；
- 登录/授权对话框在隐藏窗口内；`handleMsgBox` 检测到 `input-password`/`re-input-password`/`input-2fa` 且窗口隐藏时，会通过 `kWindowEventRemoteNeedsAttention` 通知主窗口显示提示，但不自动显示远控 UI；隐藏窗口中的音频引擎能否持续运行需要在真实桌面验证；
- 隐藏策略不改变默认把远程会话放进标签窗口的决定；空 hub 是显式点击当前设备后创建的可见窗口。

## 逐会话声音增益

- `src/rustdevice/audio_volume.rs` 定义 `PlaybackVolume`，它是 `Arc<AtomicU32>` 的 0..1000 增益句柄，默认 1.0；
- 每个 Flutter/Rust 会话在 `Session` 上持有一个句柄，`Remote::new` 把它交给该会话的音频线程；`AudioHandler` 在解码为 PCM 后按会话缩放样本，再进入原有的 PulseAudio / cpal 播放路径；
- 输出格式变化或播放流重建时，`AudioHandler` 会保留原句柄，避免增益被重置为默认值；
- FFI `session_rustdevice_audio_volume` / `session_rustdevice_set_audio_volume` 让远端页面和未来远控中心按会话读写音量；
- 生产界面目前有三处接线：仅声音面板的滑块、桌面远控工具栏中紧挨显示切换控件的声音管理菜单，以及标签式远控窗口的跨标签声音管理器；工具栏菜单只在 RustDevice 会话有声音通道时出现；
- 该能力仍然是**每会话**增益，不是中央多流混音器；多台设备同时播放时由操作系统继续混音。完整客户端构建验证仍受 `rust-webm/libwebm` 子模块网络依赖阻塞，本轮只在独立模块测试、`rustfmt` 与 Dart 分析层面验证。

## 标签式远控窗口的跨设备屏幕与声音管理器

- `RustDeviceRemoteHubControls` 被放入标签式远控窗口的顶部标签栏；它不替换原有 RustDesk 远控工具栏，而是把同一窗口中的多个会话组织成远控中心；
- 标签按 peer ID 去重，并按出现顺序分配字母 A、B…；每台设备的显示器再编号为 A1、A2、B1…。同一 peer 的多个标签只取第一个可用会话；
- 菜单“屏幕”列出当前窗口中的设备和显示器；选择后跳到对应标签并调用 `openMonitorInTheSameTab`，保留原有 RustDesk 显示切换路径；
- 菜单“声音管理”列出所有带音频通道的标签页；每行显示设备字母/名称/百分比，并通过 `applyRustDeviceAudioVolume` 调整该会话的 Rust 增益；
- 屏幕标签上的字母按当前标签窗口中的设备顺序生成；关闭/重排标签可能改变字母。远程会话默认进入标签窗口，因此多设备列表默认可用；关闭该设置或拆出单个标签后该窗口只显示本窗口内会话；
- 当前设备入口（气泡、经典视图当前行名称和图标）、隐藏远控窗口、无屏幕占位、隐藏窗口登录提示和点击远端设备的临时会话已接入；后台声音的真实运行验证仍是后续步骤。

## DeepSeek Harness 入口与控制中枢（21122）

用户已明确采用以下架构：由 `rustdevice-server` 在 21122 提供设备代理/控制中枢，设备通过 outbound WebSocket 注册；当前设备向目标设备发送“请控制某台设备”的信号，由目标设备发起控制，从而让目标设备控制其他设备或当前设备（当前设备向外共享）；DSH 也走同一中枢，目标设备负责本地 DSH，中枢只中转一个 Web 界面。

### 已实现（本轮）

- [`rustdevice-server/agent-server/`](../../rustdevice-server/agent-server/README.md)：独立 crate，默认监听 `0.0.0.0:21122`；提供 `/health`、`/api/devices`、`/api/dsh`、`/api/control`、`/ws/agent`、DSH 中继入口 `/dsh/<device-id>/...`，使用共享 Bearer token（非 loopback 绑定强制要求）。
- 设备代理接入：`WS /ws/agent?device_id=<id>&role=client|dsh&token=<hub-token>&name=<name>`；`client` 接收 `control_request`，`dsh` 接收中继请求。断开时中枢清理对应角色并通知相关 WebSocket 会话。
- 委派控制信号：当前设备 `POST /api/control {fromDevice,targetDevice,peerId,mode}`；中枢向 **目标设备**（`targetDevice` 的 `client` 连接）发送 `control_request`，目标设备应使用正常 RustDesk 连接去控制 `peerId`。`peerId` 可以是其他设备，也可以是当前设备自己（即当前设备向外共享）。目标回报的 `control_result`（`started`/`ended`/`failed`/`unsupported`）由中枢转成 `delegated_session` 推送给协调方；中枢维护 `GET /api/delegated`，目标断开时自动结束其会话并通知协调方。
- [`rustdevice-dsh-bridge/`](../../rustdevice-dsh-bridge/README.md)：新的 Node 项目（无第三方依赖），运行在 DSH 主机上。它通过 `--dsh-url`/`--dsh-token` 将 DSH 启动 token 换成私有 `dsh-auth-*` cookie，或通过 `--spawn-dsh` 自行启动 `dsh web --no-open --host 127.0.0.1 --port 0` 并读取启动 URL；随后以 `role=dsh` 连接中枢。
- DSH Web 中继：中枢在 `http://<hub>:21122/dsh/<device-id>/?token=<hub-token>` 提供入口。第一个请求校验中枢 token、签发 HttpOnly `rustdevice_dsh` cookie（12 小时，Path=/dsh）并 303 重定向到干净的 `/dsh/<device-id>/`，因此地址栏不会保留中枢 token；之后页面、静态资源、`/api/*` 与 `/api/remote.mux` WebSocket 通过该 cookie 访问。中转时中枢剥掉 `/dsh/<device-id>` 前缀并丢弃 `token` 查询参数；桥接向本地 DSH 注入自己的私有 cookie 与本地 origin。控制器和 DSH 的凭据互不转发。manifest/favicon 等公开元数据允许无 cookie 访问。
- 中继支持任意 HTTP 方法（含 body）和 DSH 唯一的 `/api/remote.mux` WebSocket；HTTP 请求/响应通过代理 WebSocket 以 base64 JSON 传输，WebSocket 帧按 text/binary 转发。manifest/favicon 等公开元数据允许无 cookie 访问，因为浏览器获取 manifest 时不带凭据。
- 本轮已做的验证：`agent-server` 通过 `cargo check`/`cargo build`，`scripts/smoke.mjs` 验证注册、设备列表、控制信号转发与断开清理；`rustdevice-dsh-bridge` 通过 `node --check`，`scripts/relay-smoke.mjs` 验证中转页面、静态资源与 WebSocket；headless Chrome 通过 21122 加载真实 DSH 页面，页面、资源、`/api/*` 返回正常，`/api/remote.mux` 有真实 DSH 流流量，控制台无错误。

### 客户端接线状态

- RustDevice 客户端已接线：
  - `lib/utils/rustdevice_dsh.dart` 每 15 秒查询 `GET <hub>/api/dsh`；设备 ID 命中时给当前设备/远端设备气泡设置 `agentAvailable`；
  - `lib/utils/rustdevice_dsh_config.dart` 负责地址推导（中枢地址留空时取 `custom-rendezvous-server`/`relay-server` 的主机并加 `:21122`）、URL 归一化与中转 URI 构造；
  - 桌面设置 General 页新增 **RustDevice DSH relay** 卡片（`DSH hub URL`、`DSH hub token`，保存在本地选项 `rustdevice-dsh-hub` / `rustdevice-dsh-token`），保存后立即刷新检测；
  - 桌面点击 agent 小气泡用默认浏览器打开中转页；手机/平板点击后由 `RustDeviceDshSheet` 用 WebView 从顶部滑入并在底部上滑返回，页面顶部有返回/关闭按钮和 `Relay :21122` 标记；
  - 手机设置页新增 DSH 中枢导航项，弹窗编辑中枢 URL/令牌并调用 `RustDeviceDsh.saveConfig`；
  - `lib/utils/rustdevice_agent.dart` 以 `role=client` 连接中枢，消费 `control_request` 并发送 `POST /api/control`（详见下节“委派控制（生产接入）”）。
- RustDevice 客户端还没有：
  - 移动端 WebView 内嵌页的真机/模拟器验证；Android 已允许 cleartext HTTP，iOS ATS 例外尚未配置；
  - 移动端作为委派目标在应用不在前台/导航器不可用时的自动呈现；移动端 WebView 页也未真机验证。
- 因此生产端已经从 RustDevice 气泡进入真实 DSH 中转页，也能通过拖拽发起委派控制；预览中的 DSH 页面与“Relay :21122”展示的是同一架构的模拟交互。

### 设计约束与注意点

- 当前 `dsh web` 默认只监听 loopback，启动 token 每进程随机生成；`DSH_WEB_URL` 只有干净 origin。DSH 的 Host authority 栅栏要求浏览器侧的 Host/Origin 匹配其监听地址或 `--trusted-host` 列表。因此桥接必须能拿到启动 token（`--dsh-url`/`--dsh-token`）或自行启动 DSH（`--spawn-dsh`）；这也是没有把它做成 DSH Host 插件的原因——当前 Host 插件 API 不暴露连接服务的 `authenticatedUrl()`/launch token。
- 若目标设备已有以服务方式运行的 DSH，重启 DSH 会更换 token，需要重启桥接或通过 `--spawn-dsh` 让桥接托管 DSH 生命周期。
- 仅 `/api/remote.mux` 这一条 WebSocket 路径被显式中继；未来 DSH 新增其他 WebSocket 端点时需要在中枢增加路由。HTTP body 采用缓冲 + base64 通过代理连接传输，适合 UI/API，不适合超大文件上传。
- 浏览器中转入口与设备代理共用同一个 hub token；应像服务器凭据一样保管，并在非可信网络前加 TLS/WireGuard 或 TLS 反向代理（此时 URL 变为 `https://...`）。
- 桌面设置卡解决了 hub 地址与 token 的配置；但设置只作用于本机客户端。中枢地址未配置且 ID/中转服务器主机也无法推导时，不会显示 agent 气泡。
- 中枢的 DSH 中转会话保存在内存中：重启中枢会让已打开的浏览器页面 401，需要刷新页面重新交换 token；DSH 桥接会自动重连。

## 委派控制（生产接入）

方向语义仍是“拖动源 = 被控/发送方，落点 = 控制/接收方”，但生产新增了两条路径：

1. **落点是当前设备**：保持原有行为——当前设备调用 `connect` 控制拖动源，并写入 `RustDeviceLinkStore`。
2. **落点是其他设备**：当前设备只做协调，调用 `POST /api/control {fromDevice: 本机ID, targetDevice: 落点设备ID, peerId: 拖动源ID, mode}`；中枢把 `control_request` 发给落点设备的 `RustDeviceAgent`，由落点设备发起真正的 RustDesk 连接。这同时覆盖：
   - 远端 A 拖到远端 B：B 控制 A；
   - 当前设备拖到远端 B：B 控制当前设备，即当前设备向外共享。

实现细节：

- `RustDeviceAgent.start()` 调用 `RustDeviceDsh.start()` 以共享中枢地址/令牌，读取 `mainRustdeviceLocalInfo()` 取得本机 ID/名字，并连接 `<hub>/ws/agent?device_id=<id>&role=client&token=<token>&name=<name>`。断线按 1s→20s 退避重连；设置卡修改中枢/令牌后会触发重连。
- 收到 `control_request` 后，桌面目标端按 `mode` 对 `peerId` 调用 `mainRustdeviceSetMediaMode` + `newRemoteDesktop`（若已有会话则直接显示窗口），再调用 `showRemoteHub(peerId)` 把默认隐藏的新远控窗口显示出来；同时把该会话写入目标端自己的 `RustDeviceLinkStore`（由既有轮询在会话结束时清理），并回报 `control_result {status:'started'}`。目标端随后每 2 秒轮询 `peerGetSessionsCount`，发现会话消失后回报 `ended`；若 45 秒内一直未建立会话则按失败结束。目标端不携带密码，连接仍走 RustDesk 正常认证/批准。
- 手机/平板目标端在应用 UI/导航器可用时，通过 `globalKey.currentContext` 调用与手动连接相同的 `connect` 流程打开 `RemotePage`；若导航器不可用（进程不在前台/未启动）则回报 `status:'unsupported'`。桌面目标端仍使用隐藏窗口 + `showRemoteHub` 的路径。
- 当前设备拖拽时会用 `_sourceMode(source)` 与请求通道求交集：当前设备的卫星开关因此会影响之后的向外共享请求；远端设备源关闭后也不会再被请求该通道。
- 委派成功后，当前设备上的 `RustDeviceAgent` 维护 `delegatedLinks`（`BubbleLink(fromId: source, toId: target)`）用于绘制；目标设备则把会话写入自己的 `RustDeviceLinkStore`，按普通的本机控制连线显示并随会话结束清理。当前设备侧源设备卫星关闭对应通道时会从委派连线移除该通道（同时原有本机控制连线逻辑继续生效）。连线状态由纯状态类 `RustDeviceDelegatedLinks` 管理：协调方收到 `delegated_session` 的 `started`/`ended`/`failed`/`unsupported` 后增删连线；若失败通知先于 `POST /api/control` 响应到达，会记住失败键，避免稍后又把连线加回去。目标端断开时中枢也会向协调方推送 `ended`。当前设备重新连上中枢后，目标端会把仍存活的会话重新上报 `started`，中枢据此重建会话并再次通知协调方；协调方自己重连/重启时还会查询 `/api/delegated?fromDevice=<本机ID>` 并用 `restoreFromSessions` 恢复仍活动的连线（已结束的请求用墓碑忽略，避免恢复请求与结束通知竞态）。
- `canConnect` 的规则：任意两个在线设备可连接；落点是当前设备时保持原行为，否则要求中枢已配置。未配置中枢时仍只允许远端 → 本机。
- 当前设备向外共享并不需要目标设备实际加入当前设备的设备列表；目标设备只用 `peerId` 发起连接，能否连接受 RustDesk ID/中继/密码/批准约束。

验证：`flutter/tool/rustdevice_agent_smoke.dart` 使用与生产相同的 URL/模式辅助函数，以真实 Dart WebSocket 连接中枢，收到 `POST /api/control` 触发的 `control_request` 后回报 `control_result`；中枢 `scripts/smoke.mjs` 进一步验证了 `started`/`ended` 通知、目标断开清理、`failed` 结果与 `/api/delegated`；`rustdevice_agent_config_test.dart` 4 个与 `rustdevice_delegated_links_test.dart` 9 个测试覆盖代理 URL、模式映射、委派请求体、连线生命周期、重连恢复与失败先于响应的竞态。真实目标端的 RustDesk 建连仍需在完整客户端中运行验证。

## 远端设备源开关（生产接入）

- 气泡视图的远端设备卫星点击现在会更新 `RustDeviceBubbleTerminal` 的源状态（屏幕 / 声音），保持到本次应用会话结束；切换气泡 / 经典视图不会重置；
- 关闭某个通道时，适配器调用 `RustDeviceLinkStore.removeSourceChannel` 只移除该设备连线的对应位，两路都关闭则移除连线；
- 同时通过新的 `kWindowEventRustDeviceDisableSource` 事件通知所有远控窗口，把对应活动标签的媒体模式改成 `当前模式 & ~关闭通道`；关闭屏幕时会停止捕获，关闭声音时会静音（Rust 端现有 `rustdevice_set_media_mode` 支持运行中切换）；
- 重新启用源后，再次拖动该远端设备或对应卫星会把新通道与现有连线合并：先更新 `RustDeviceLinkStore` 的模式，再通过 `kWindowEventRustDeviceSetSourceMode` 把精确媒体模式应用到会话；不会新建第二个连接；
- 当前设备卫星开关现在会影响之后的委派控制请求（包括当前设备向外共享时的请求模式），但不会实时改变已经建立的会话；
- 该功能的真实连接行为（尤其是隐藏窗口中的模式切换、两路都关闭后的会话去留）仍需要在完整客户端验证；本环境只能做静态分析。

## 蓝牙切换

流程见根 README。实现细节：

1. `RustDeviceLinkStore` 的连线 `bluetooth` 标志用于节点上的蓝牙角标与清理首选输出；
2. Android：
   - `MainActivity` 新增 `rustdevice/bluetooth` 通道：`requestBluetooth`、`openBluetoothSettings`、`getBluetoothAudioState`；
   - `requestBluetooth` 只申请 `BLUETOOTH_CONNECT`（Android 12+），低版本直接许可；`getBluetoothAudioState` 读取蓝牙开关与 A2DP 连接状态；
   - Manifest 声明 `BLUETOOTH`（≤30）、`BLUETOOTH_ADMIN`（≤30）与 `BLUETOOTH_CONNECT`；
   - A2DP 已连接即视为可以交给系统路由；如果系统输出没有暴露蓝牙名称，也不会误报失败；
3. Windows / Linux：
   - `audio_output_devices()` 枚举 cpal 或 PulseAudio sink；
   - `is_bluetooth_output()` 根据 `bluetooth`/`bluez`/`a2dp`/`airpods`/`buds` 等特征自动匹配；
   - 没有特征匹配时，UI 提供输出列表，让用户明确选择蓝牙耳机/音箱；
   - `main_rustdevice_open_bluetooth_settings()` 在桌面系统打开蓝牙设置；
4. `AudioHandler::start_audio` 读取首选输出：
   - Linux：`Simple::new(..., Some(sink), ...)`，失败时重试默认 sink；
   - 其他平台：在 cpal 输出中按名称查找，找不到或不在时回退默认设备；
5. 无法识别的输出名不会导致会话失败，只会回退或让用户选择。

### 限制

- 蓝牙切换不会实时迁移已经播放中的音频流；它作用于新开始的会话。要迁移现有会话，先关闭该声音会话，再重新拖动声音卫星；
- 仅声音模式是触发蓝牙询问的条件；完整“桌面+声音”会话不会自动请求蓝牙；
- “近距离”依据是同一局域网内可被 RustDesk 发现，不是 BLE RSSI 测距。

## 多设备声音

- 连接状态保存在进程级单例 `RustDeviceLinkStore.instance` 中，切换视图后仍保留连线；
- 每个声音会话使用自己的 RustDesk 会话、独立的客户端音频线程和输出流；
- 气泡画布允许多条连接到不同远端设备，声音源计数徽标显示合并路数；
- 应用内不做 PCM 混合，因此不会产生额外的重采样/编码，也不会引入服务端混音协议；
- 系统混音能力（WASAPI shared、PulseAudio/PipeWire、AAudio）决定最终能否同时输出。Linux 上 PulseAudio/PipeWire 会混合多路；Windows 默认共享模式通常也可以；Android 多个 AAudio 流一般可用。若个别设备强制独占输出，需要系统层调整。

## 打包与命名

- 用户可见与打包层已统一为 RustDevice / `rustdevice`：Android 应用标签、通知渠道（`RustDevice` / `RustDevice Service`）、深链 `rustdevice://`、运行期 `APP_NAME`、配置/日志目录；Linux 窗口标题与图标名、可执行文件 `rustdevice`、`rustdevice.desktop`、`rustdevice-link.desktop`、`rustdevice.service`、DEB 包名 `Package: rustdevice`、安装目录 `/usr/share/rustdevice` 与 `/usr/bin/rustdevice`（postinst 创建）以及图标 `rustdevice.png/.svg`。
- 运行期 `APP_NAME` 为 `RustDevice`，用户数据目录（Linux `~/.config/rustdevice`，Android `app_flutter`）与日志目录随之使用该名称。本轮调试把 Linux 主机 `HOME` 指向项目内 `debug/runtime/home`，即配置在 `debug/runtime/home/.config/rustdevice`、日志在 `debug/runtime/home/.local/share/logs/RustDevice`；正常用户运行仍使用默认 Home。
- 为保持上游源码、ABI 与构建流程兼容，内部 crate 名 `rustdesk`、动态库 `librustdesk.so`、导出符号 `rustdesk_core_main`、服务端二进制 `hbbs`/`hbbr` 仍保留原名；它们不是用户可见品牌。
- Windows MSI、macOS 打包脚本、旧式 AppImage/非 Flutter 分支中仍有部分写死为 RustDesk 的路径与 `.app`/`.dmg` 名称，本轮只完成了 Linux DEB 与 Android APK 的改名与构建；若发布 Windows/macOS，请按 `preprocess.py --app-name RustDevice` 或同名脚本对齐。
- 仓库/交付：`rustdevice/` 已初始化为独立 git 仓库（`main`），`.gitignore` 排除构建产物、生成桥接文件、本地密钥/配置与 `.apk/.deb` 等包文件；打包产物统一放在工作区根 `dist/`，由 `build.py publish_to_dist` 与手工 APK 复制维护；
- Linux DEB 的 `res/DEBIAN/*` 已按 `rustdevice` 更新 symlink、systemd 服务管理、卸载清理与 purge 配置目录；DRM 的私有库目录 `/usr/lib/rustdesk/libdrmtap.so.0` 属于 Rust 运行期按绝对路径 dlopen 的内部 ABI，本轮 `--no-drm` 构建不涉及，未改动。

## 本地验证

```bash
# 气泡组件
cd flutter/packages/rustdevice_bubble
flutter analyze
flutter test

# 独立 Rust 模块（从 rustdevice/flutter/packages/rustdevice_bubble 回到 rustdevice/）
cd ../../..
ROOT=/home/qunikin/Project/WorkSpace/RustDevice
mkdir -p $ROOT/debug/tools
rustc --edition 2021 --test src/rustdevice/audio_volume.rs --target x86_64-unknown-linux-musl -C linker=rust-lld -o $ROOT/debug/tools/rustdevice-audio-volume-test   # 需要 musl 目标
$ROOT/debug/tools/rustdevice-audio-volume-test
rustc --edition 2021 --test src/rustdevice/mod.rs -o $ROOT/debug/tools/rustdevice-tests   # 需要本机链接器
$ROOT/debug/tools/rustdevice-tests

# 仅 UI 预览
cd tools/rustdevice_bubble_preview
flutter pub get
flutter run -d chrome
# 桌面：/?platform=desktop
# 平板：/?platform=tablet
# 远控 + 声音管理：/?platform=desktop&view=remote&screen=A1&sound=1
# 无屏幕占位：/?platform=desktop&view=remote&screen=C1
# 临时管理：/?platform=desktop&view=remote&target=100100106
# DSH：/?platform=tablet&view=dsh&device=100100100
# 仅气泡画布：/?bare=1
```

本轮实际运行过的验证：

- `flutter analyze`（`rustdevice_bubble`）：无问题；
- `flutter test`（`rustdevice_bubble`）：44 个测试全部通过，覆盖设备点击回调下的选择保持、布局、卫星开关、Agent、长按菜单（含仅重启单动作）、任意设备拖动、禁用卫星、指针弹簧跟随、松手惯性衰减、软边界越界回弹、邻泡避让与限速、均匀整理/拖动后侧向保持、向下弧线与 16–40px 限幅、仅双通道渐变、统一淡灰边缘、明暗调色板、离线无斜杠/手动关闭斜杠、Agent 星芒图标和仅声音面板音量滑块；
- 预览应用 `flutter analyze`：无问题；`flutter build web --release --no-web-resources-cdn` 成功；headless Chrome + CDP 验证水中悬浮拖拽（跟手、推开邻泡、松手飘动与整理回位）、新设备入场、当前设备打开远控、临时管理、卫星切换、长按电源菜单、当前设备向远端共享、Agent 打开新标签页、平板滑入 DSH 与上滑关闭，并重生成 `docs/images/` 9 张截图；
- 桥接生成：`flutter_rust_bridge_codegen 1.80.1`（源码构建，含 `uuid`）从 `src/flutter_ffi.rs` 生成 `flutter/lib/generated_bridge.dart`、`generated_bridge.freezed.dart` 与 `src/bridge_generated*.rs`。ffigen 的 libclang 需要能解析 `stdbool.h` 等标准头，否则会生成错误的 `Pointer<bool>` 绑定；通过把 conda GCC 与 sysroot 的 include 目录加入 `CPATH` 后生成正确。`generated_bridge.dart` 与 `rustdevice_bluetooth.dart` 通过 `flutter analyze --no-pub`；Dart 全量编译与产物构建成功；
- 真实构建：Android arm64 debug APK（完整版 `--build-number 2075`、versionCode 2075；分 ABI 版 `--build-number 4075` → versionCode 6075）在 Xiaomi 24091RPADC（Android 17）上安装运行，应用标签/通知/深链为 RustDevice；Linux Rust `librustdesk.so`（`--features flutter --lib`）与 Flutter Linux bundle 构建成功，`python3 build.py --flutter --no-drm --skip-cargo` 产出 `rustdevice-1.5.5.deb`，`build.py` 现已通过 `publish_to_dist` 直接发布到工作区 `../dist/rustdevice-1.5.5-amd64.deb`；DEB 经 `dpkg-deb -I/-c` 校验并解包直接运行 `--server`/`--tray`/GUI/`--connect`；本轮修复 CM 状态同步后用新 bundle 重打包 `dist/rustdevice-1.5.5-amd64.deb` 并再次校验；
- 本地服务端/真机：`hbbs`/`hbbr` release 构建并运行（服务端使用独立 HOME 隔离配置），平板 ID 清数据前 `1338677671`（更早 `1376949857`），清数据后 hub/Agent 设备 ID `1440357761`；Linux 主机 ID `169497156` 注册到本地 hbbs；主机收藏仍为旧平板 ID `1338677671`；DSH 桥接以主机 ID `169497156` 注册 `role=dsh`。
  - 前序：Linux 主机 `--connect 1376949857 --password <一次性密码>` 建立真实会话，主机日志出现 `Session 1376949857 start`、`Received first video frame`、`create AV1 decoder success`、`recved audio format, sample rate=48000`；手机 `AudioRecord` 以 48kHz 双声道采集，远控窗口实际显示手机 3200×2136 屏幕；
  - 本轮（手机控主机，Wayland 单屏→多屏）：手机在“连接”页把 `ubuntu2610` 气泡拖到“当前设备”，主机端 Wayland xdg-desktop-portal 选择框选中 `SAC 25"` 并“分享(S)”。主机日志出现 portal 响应（stream `1920x1080`、position `[1536,0]`）、GStreamer `PLAYING`、`fill_displays()`、`#displays=1 ... rects: [((1536, 0), 1920, 1080)]`、`encoder: AV1`、`new video service: monitor0`、`initial quality: 0.67`、`Enter audio service inner loop`；手机进入真实远控页（`加密直连 (TCP)`、`原始尺寸`、`AV1` 等），`AudioTrack` 持续播放，手机截图实际显示主机桌面（Chrome + DSH 页面）；会话保持在线，主机 `--cm` 子进程存活；用户确认“已建立：手机能看到主机桌面”；随后切换 `--server` 模式多选两块屏（见下条）；
- 手机真机 DSH：当前设备/主机气泡出现 agent 小气泡；点击主机气泡的 agent 后在应用内 WebView 打开 `http://10.222.137.205:21122/dsh/169497156/`（主机名 `ubuntu2610`），实际加载 DeepSeek Harness 工作区/会话（`Relay :21122`）；更早也验证过 `/dsh/1376949857/`；顶部返回可回到设备列表；本轮按 A6 已删除底部上滑关闭与顶部 Relay 徽标（预览/编译验证；真机 DSH 未在本轮重新打开点验）；
- Android 服务启动/权限：手机需在「共享屏幕 → 启动服务」中授予「显示在其他应用上层」（`SYSTEM_ALERT_WINDOW`）、录屏（MediaProjection）、麦克风与通知权限；首次未授权麦克风时 `enable-audio` 被写成 `N`，授权后需重启应用并打开「音频录制」开关（或配置 `enable-audio = 'Y'`）才能串流声音。`MainService` 只有在服务启动后才注册设备 ID；仅打开主界面时 agent/DSH 可用但 hbbs 看不到该 ID；
- 移动端 DSH 页面 `lib/mobile/widgets/rustdevice_dsh_sheet.dart` 已在上述真机流程中验证（主机 DSH 与较早的手机本机 DSH）；`rustdevice_dsh_config_test.dart` 3 个、`rustdevice_agent_config_test.dart` 4 个、`rustdevice_delegated_links_test.dart` 9 个测试通过；
- 21122 中心冒烟 `scripts/smoke.mjs` 与 `tool/rustdevice_agent_smoke.dart` 通过；委派控制、会话生命周期与重连恢复由冒烟/单元测试覆盖，未在真机完成拖拽委派全链路；
- 客户端 `flutter pub get` 成功；`rustdevice_agent.dart`、`rustdevice_agent_config.dart`、`rustdevice_dsh.dart`、`rustdevice_dsh_config.dart`、`rustdevice_bubble_terminal.dart`、`mobile/widgets/rustdevice_dsh_sheet.dart`、`mobile/pages/settings_page.dart`、`rustdevice_link_store.dart`、`rustdevice_original_view.dart`、`rustdevice_remote_hub_controls.dart`、`remote_tab_page.dart`、`multi_window_manager.dart`、`main.dart`、`server_model.dart` 经 `flutter analyze --no-pub` 检查无新增错误；
- Rust `audio_volume` 模块 3 个单元测试经 `rustc --test`（musl + rust-lld）通过；`rustfmt` 检查通过。
- CM 状态同步修复（本轮）：`flutter/lib/models/server_model.dart` 的 `_addTab` 在新客户端/重连加入时取消上一客户端安排的 3 秒 `cmHiddenTimer`，且仅当所有客户端都已授权时才自动最小化；`flutter/lib/main.dart` 的 `showCmWindow` 改为即使 opacity 已为 1 也恢复被最小化的 CM 窗口。修复了“桌面端卡在请求访问你的设备...”的状态竞争；修复后单次真实连接中 CM 窗口/子进程正常，用户确认连接成功；
- Wayland 限制与主机稳定性：主机处于 Wayland 会话，原生 RustDesk 只能通过 xdg-desktop-portal 选**一块**屏幕共享，不能共享全部屏幕；选择必须在主机端系统 portal 弹窗完成。强制 X11 采集在 XWayland 下会黑屏，且用户系统不能切到 X11，因此不采用 X11 绕过。上一轮在 XWayland + 多次重叠重试下，主机 Flutter 进程（`io.flutter.ui`）出现 `trap invalid opcode`、AT-SPI 记录 app/CM 无响应，主机在 14:00 左右重启（无内核 panic/OOM 记录）；本轮改用原生 Wayland + 上述 CM 修复后单次连接稳定。重复连接/断线恢复仍需更多验证；
- 调试文件位置：本轮新增脚本、日志、截图、运行时配置、工具链与签名密钥均在项目内：`debug/`、`.toolchain/`、`signing/`、`dist/`；仓库拆分后 `rustdevice/` 为独立 git 仓库，`debug/`、`.toolchain/`、`signing/`、`dist/` 与根 README 留在工作区根目录、不属于项目仓库；`/home/qunikin/rustdevice-toolchain` 仅保留兼容符号链接；应用运行时 IPC 套接字仍为 `/tmp/RustDevice-1000`、adb 日志为 `/tmp/adb.<uid>.log`（系统/运行时）。


- 启动断言根因与修复：6073 第二次/第三次启动出现 Flutter `child == _child` 断言（framework.dart:6892）。根因是 `ConnectionPage` 的 `Obx` 读取 `peerCardUiType`，而 `PeerTabPage` 首次挂载时从已保存选项赋值该 Rx；GetX `firstRebuild` 使第一次赋值即使值相同也通知，导致 `Obx` 在 `PeerTabPage` 挂载过程中重建 `CustomScrollView`，触发 `SingleChildRenderObjectElement.forgetChild`。清数据/重装只清掉已保存选项，故暂时正常、再次保存后复现。修复：`ConnectionPage.initState` 预载 `peerCardUiType` 消费首次通知（Obx 尚未订阅），`PeerTabPage` 同值加载不再触发重建，`Obx` 仅响应真实视图切换；保留气泡模式 `NeverScrollableScrollPhysics` 与稳定 `ValueKey`。6075 在保留旧数据（`peer-card-ui-type='3'` 等）下连续 3 次启动正常；保存选项 `'2'` 可进入列表、恢复 `'3'` 回到气泡，均无断言；用户确认连接 ID/重命名同步、安卓禁滑、双击三点菜单、统一卡片背景与白色图标均正常。清数据后已重填 ID 服务器 `10.222.137.205:21116` + key、恢复 DSH 中枢选项；平板新设备 ID `1440357761`，主机 `169497156`；
- 本轮 A 端微调：删除主气泡左上在线绿点；离线小气泡灰化且无斜杠，仅在线手动关闭源显示斜杠；被拖气泡对邻泡的推力变小并设 `maxNeighbourSpeed = 280 px/s` 上限；拖放结束后用 `BubbleLayout.uniformFromPositions` 按当前方位重排为均匀环，拖到右侧的气泡留在右侧；Agent 小气泡与预览 DSH 设备标签改为 `Icons.auto_awesome_rounded`；生产 `RustDeviceDshSheet` 与预览 DSH 页删除底部上滑关闭/提示和 `Relay :21122` 徽标，保留顶部退出。预览已重新构建并重生成 `docs/images/` 9 张截图；`flutter analyze` 对预览无问题，生产 DSH sheet/remote_toolbar 无新增错误；
- Round 43 交互修正：安卓连接页气泡模式下 `CustomScrollView` 使用 `NeverScrollableScrollPhysics`，避免首页纵向滑动抢占气泡拖动；气泡主节点新增双击回调（`onDoubleTapDown/onDoubleTap`），非当前设备双击调用共享 `showRustDevicePeerMenu`，弹出对应 peer tab 的原视图三点菜单（连接、传输文件、查看摄像头、终端、请求批准、中继、收藏/重命名/删除等）；新增共享 `rustDevicePeerName`（用户 alias/重命名优先，否则格式化连接 ID）并在 grid/tile/list/bubble 四视图统一作为主名称；`rustDevicePeerDeviceName` 保留 `username@hostname`（或隐藏用户名选项）作为 grid 底部、tile 副标题与气泡 tooltip 的次级设备名；重命名写入 alias 后气泡与原视图同步更新；气泡包新增 `BubblePlatformGlyph`，复用原视图的 `win/mac/linux/android.svg` 并新增 `tablet.svg`，大气泡背景改为原视图卡片同款 `str2color(id+platform, 0x7f)` 平铺色（不再用独立 curated pastel 渐变），文字与平台图标统一为**纯白色**（离线文字 72% 白）；平台图标使用原视图矢量资产（不随主题/文字颜色变化），Linux 用 Tux 矢量图标、Android 平板（当前设备按最短边 ≥600dp，远端按 Xiaomi-24091RPADC 等型号/Pad/Tablet 识别）用平板图标，原视图卡片与当前设备头部同步；预览重建并重新生成 9 张图；
- 本轮 B 端 Wayland 多屏：只用 GUI 内嵌服务时 `is_server_running()` 为 false，走 RemoteDesktop portal 只能选单屏；改为 `rustdevice --server`（并启动 `--tray`/主界面）后走 ScreenCast portal（`multiple=true`），主机 Wayland 弹窗可同时选中内置显示器与 `SAC 25"`。主机 server 日志出现 `restore_token`、`#displays=2, primary=0, rects: [((1536, 0), 1920, 1080), ((0, 0), 2560, 1600)]`、`new video service: monitor0/monitor1`（AV1 1920×1080 / 2560×1600）；手机新 APK 出现 A1/A2 并可切换（用户确认）。`wayland-restore-token` 已写入 `debug/runtime/home/.config/rustdevice/RustDevice_local.toml`；后续连接的自动恢复尚待再次连接验证；
### 本轮构建环境与关键修复

- 工具链位于项目内 `.toolchain/`（约 8.9GB，不提交；`/home/qunikin/rustdevice-toolchain` 仅保留指向它的兼容符号链接）：JDK 17、Android SDK（platform 36 / build-tools 36.0.0 / platform-tools / NDK 28.2.13676358）、Gradle 8.11.1、vcpkg（x64-linux 与 arm64-android）、g++-15 Linux sysroot、Flutter 3.24.5、cargo-ndk 3.1.2、`flutter_rust_bridge_codegen 1.80.1`（源码构建，含 `uuid`）。早期 `/tmp/aosprep` 已迁移到 `.toolchain/aosprep`；`debug/toolchain/hostcc` 是 CMake 使用的 g++-15/llvm 包装。
- `rust-webm` 的 `libwebm` 子模块从 GitHub 镜像检出到 cargo checkout（避开不可达的 `chromium.googlesource.com`）；`vcpkg` 的 aom/libvpx/libyuv/ffmpeg/opus 等源码从可用镜像/缓存准备，ffmpeg 使用 Gitee 镜像的等价源码包并校验 SHA512。
- Rust Android：用 NDK clang 作为 target 编译器、`BINDGEN_EXTRA_CLANG_ARGS_*` 补充 clang 资源目录 `stddef.h`；host 依赖使用独立 OpenSSL 3（避免系统 OpenSSL 4 导致 `openssl-sys` 失败）；`src/flutter_ffi.rs` 修正 `MediaMode::BOTH.bits()` 类型错误。
- Linux DEB：因系统无 g++ 且 conda GCC 16 与 sysroot 头/旧代码不兼容，提取 Ubuntu g++-15 到 Linux sysroot；ffmpeg/GTK/gstreamer 等运行时与开发包全部解包到 sysroot；`pkg-config` 使用 wrapper 关闭 pkgconf 的 prefix 重定位；`libwebm` 需要 `<cstdint>`（通过 `CXXFLAGS=-include cstdint`）；`flutter/linux/CMakeLists.txt` 增加 `wayland-scanner` 在 sysroot 下的路径回退；`-Werror=maybe-uninitialized` 由编译 wrapper 降级为警告；host OpenSSL 3 覆盖系统 OpenSSL 4。cmake/ninja 来自 conda buildtools，`debug/toolchain/hostcc` 补齐 `cc/c++/clang` 等入口；CMakeCache 中旧的 `/tmp/hostcc` 路径已改指项目内。
- 手机端首次安装 APK 需要先卸载签名/版本不同的旧 RustDesk 1.4.6；当前应用标签为 RustDevice。旧应用可能在本机桌面留下仍显示 RustDesk 的快捷方式，属于 MIUI 桌面残留，不是新 APK 的名称。
- release APK 已用本地开发密钥（`signing/rustdevice-signing.jks`，由不提交的 `flutter/android/key.properties` 指向）构建，`apksigner` 校验通过；平板当前运行 debug 分 ABI APK（versionCode 6075），与 release/完整 debug（2075）签名不同不能相互覆盖。DEB 未进行系统级 `dpkg -i`（环境无 root），仅解包运行验证。纯声音后台、蓝牙真机切换、`A1/A2/B1` 选择器、逐流音量 UI 与拖拽委派真机全链路仍待补测。
- 主机为 Wayland：正常 DEB 服务模式（`rustdevice --server`）走 ScreenCast portal，可同时选中两块屏，控制端显示 A1/A2 并切换（已在主机 `--server` + `--tray`/GUI 下真机验证）；仅运行 GUI 内嵌服务时退回 RemoteDesktop portal，只能单屏。GNOME portal 仍要求主机端首次授权选择，不能把全部屏幕合成一个虚拟屏，也不能完全由控制端枚举/指定屏幕；强制 X11 会黑屏，不采用。成功多选后 `restore_token` 已保存，后续自动恢复有待验证。上一轮 XWayland + 重叠重试导致主机 Flutter/CM 无响应并重启；本轮用原生 Wayland + CM 状态同步修复 + `--server` 模式后当前多屏连接稳定。更多重复连接、断线重连和 DSH 页真机点验仍待补。
