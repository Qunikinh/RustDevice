import 'package:flutter/material.dart';

const _dshBackground = Color(0xFF080D18);
const _dshPanel = Color(0xFF0D1424);
const _dshCard = Color(0xFF131C2F);
const _dshLine = Color(0xFF1F2A3F);
const _dshText = Color(0xFFE7ECF5);
const _dshMuted = Color(0xFF8390A8);
const _dshAccent = Color(0xFF5B7CFA);
const _dshCyan = Color(0xFF38BDF8);
const _dshGreen = Color(0xFF34D399);

class PreviewDshPage extends StatelessWidget {
  const PreviewDshPage({
    super.key,
    required this.deviceName,
    required this.deviceId,
    this.onClose,
  });

  final String deviceName;
  final String deviceId;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _dshBackground,
      child: SafeArea(
        child: Column(
          children: [
            _DshHeader(
              deviceName: deviceName,
              deviceId: deviceId,
              onClose: onClose,
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final showSidebar = constraints.maxWidth >= 820;
                  return Row(
                    children: [
                      if (showSidebar) const _DshSidebar(),
                      Expanded(child: _DshChat(deviceName: deviceName)),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DshHeader extends StatelessWidget {
  const _DshHeader({
    required this.deviceName,
    required this.deviceId,
    required this.onClose,
  });

  final String deviceName;
  final String deviceId;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: const BoxDecoration(
        color: _dshPanel,
        border: Border(bottom: BorderSide(color: _dshLine)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: const LinearGradient(
                colors: [Color(0xFF2563EB), _dshCyan],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x552563EB),
                  blurRadius: 14,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          const Text(
            'DeepSeek Harness',
            style: TextStyle(
              color: _dshText,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
            ),
          ),
          const Spacer(),
          _DshPill(
            icon: Icons.auto_awesome_rounded,
            label: deviceName,
            color: _dshAccent,
            tooltip: 'Harness device $deviceId',
          ),
          if (onClose != null) ...[
            const SizedBox(width: 8),
            _DshIconButton(
              icon: Icons.close_rounded,
              tooltip: '关闭',
              onTap: onClose!,
            ),
          ],
        ],
      ),
    );
  }
}

class _DshPill extends StatelessWidget {
  const _DshPill({
    required this.icon,
    required this.label,
    required this.color,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final Color color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withOpacity(0.11),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
    if (tooltip == null) return content;
    return Tooltip(message: tooltip!, child: content);
  }
}

class _DshIconButton extends StatelessWidget {
  const _DshIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: Colors.white.withOpacity(0.04),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, size: 18, color: _dshMuted),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

class _DshSidebar extends StatelessWidget {
  const _DshSidebar();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 232,
      decoration: const BoxDecoration(
        color: _dshPanel,
        border: Border(right: BorderSide(color: _dshLine)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 10),
            child: Row(
              children: [
                const Text(
                  'SESSIONS',
                  style: TextStyle(
                    color: _dshMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.add_rounded,
                  color: _dshMuted.withOpacity(0.9),
                  size: 18,
                ),
              ],
            ),
          ),
          const _DshSessionTile(
            icon: Icons.terminal_rounded,
            title: 'rustdevice-agent',
            subtitle: 'RustDevice workspace',
            selected: true,
          ),
          const _DshSessionTile(
            icon: Icons.monitor_heart_rounded,
            title: 'screen-manager',
            subtitle: 'Capture + audio relay',
          ),
          const _DshSessionTile(
            icon: Icons.public_rounded,
            title: 'network-check',
            subtitle: 'Relay health',
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: _dshCard,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _dshLine),
            ),
            child: const Row(
              children: [
                Icon(Icons.lock_rounded, size: 15, color: _dshGreen),
                SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Relay online',
                        style: TextStyle(
                          color: _dshText,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'device bridge · port 21122',
                        style: TextStyle(color: _dshMuted, fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DshSessionTile extends StatelessWidget {
  const _DshSessionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.selected = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: selected ? _dshAccent.withOpacity(0.14) : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: selected ? _dshAccent.withOpacity(0.26) : Colors.transparent,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
        child: Row(
          children: [
            Icon(
              icon,
              size: 17,
              color: selected ? _dshCyan : _dshMuted,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? _dshText : _dshText.withOpacity(0.82),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _dshMuted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DshChat extends StatelessWidget {
  const _DshChat({required this.deviceName});

  final String deviceName;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: _dshLine)),
          ),
          child: Row(
            children: [
              const Icon(Icons.terminal_rounded, size: 16, color: _dshCyan),
              const SizedBox(width: 8),
              const Text(
                'rustdevice-agent',
                style: TextStyle(
                  color: _dshText,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: _dshGreen,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'connected · $deviceName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _dshMuted, fontSize: 11.5),
                ),
              ),
              const _DshPill(
                icon: Icons.graphic_eq_rounded,
                label: 'Live',
                color: _dshGreen,
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 700;
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  compact ? 18 : 34,
                  22,
                  compact ? 18 : 34,
                  16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _DshMessage(
                      fromUser: true,
                      child: Text(
                        '查看当前设备的屏幕与声音连接，给我一个状态摘要。',
                        style: TextStyle(
                          color: _dshText,
                          fontSize: 13.5,
                          height: 1.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    _DshAssistantMessage(
                      deviceName: deviceName,
                      compact: compact,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: _dshLine)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: _dshCard,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _dshLine),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.chat_bubble_outline_rounded,
                          size: 17, color: _dshMuted),
                      SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          style: TextStyle(color: _dshText, fontSize: 13),
                          cursorColor: _dshCyan,
                          decoration: InputDecoration(
                            hintText: 'Message DeepSeek Harness…',
                            hintStyle: TextStyle(
                              color: _dshMuted,
                              fontSize: 13,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      Icon(Icons.attach_file_rounded,
                          size: 18, color: _dshMuted),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: _dshAccent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x554D7CFF),
                      blurRadius: 16,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.arrow_upward_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DshMessage extends StatelessWidget {
  const _DshMessage({required this.child, this.fromUser = false});

  final Widget child;
  final bool fromUser;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 640),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        decoration: BoxDecoration(
          color: fromUser ? _dshAccent.withOpacity(0.18) : _dshCard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: fromUser ? _dshAccent.withOpacity(0.32) : _dshLine,
          ),
        ),
        child: child,
      ),
    );
  }
}

class _DshAssistantMessage extends StatelessWidget {
  const _DshAssistantMessage({
    required this.deviceName,
    required this.compact,
  });

  final String deviceName;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return _DshMessage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: _dshAccent.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  size: 13,
                  color: _dshCyan,
                ),
              ),
              const SizedBox(width: 9),
              const Text(
                'DeepSeek Harness',
                style: TextStyle(
                  color: _dshText,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'just now',
                style: TextStyle(color: _dshMuted, fontSize: 10.5),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '已连接到 $deviceName。当前状态如下：',
            style: const TextStyle(
              color: _dshText,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 10),
          const _DshBullet('屏幕通道在线，可在远控窗口中选择屏幕。'),
          const _DshBullet('声音串流已接入，可在声音管理器中分别调节音量。'),
          const _DshBullet('设备通过 21122 端口中转，当前会话保持加密。'),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF09101E),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: _dshLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r'$ rustdevice sessions --active',
                  style: TextStyle(
                    color: _dshCyan,
                    fontSize: compact ? 10.5 : 11.5,
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'screen   streaming   12 ms\n'
                  'audio    streaming    8 ms\n'
                  'relay    21122  connected',
                  style: TextStyle(
                    color: const Color(0xFFA8B6CD),
                    fontSize: compact ? 10.5 : 11.5,
                    height: 1.5,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DshBullet extends StatelessWidget {
  const _DshBullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Icon(Icons.circle, size: 5, color: _dshCyan),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Color(0xFFC5CFE0),
                fontSize: 12.5,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PreviewDshSheet extends StatefulWidget {
  const PreviewDshSheet({
    super.key,
    required this.deviceName,
    required this.deviceId,
    required this.onClosed,
  });

  final String deviceName;
  final String deviceId;
  final VoidCallback onClosed;

  @override
  State<PreviewDshSheet> createState() => _PreviewDshSheetState();
}

class _PreviewDshSheetState extends State<PreviewDshSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_closing) return;
    setState(() => _closing = true);
    await _controller.reverse();
    if (mounted) widget.onClosed();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, -1),
        end: Offset.zero,
      ).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
      ),
      child: Material(
        color: _dshBackground,
        child: PreviewDshPage(
          deviceName: widget.deviceName,
          deviceId: widget.deviceId,
          onClose: _close,
        ),
      ),
    );
  }
}
