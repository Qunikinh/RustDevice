import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:rustdevice_bubble/rustdevice_bubble.dart';

import 'dsh_page.dart';
import 'open_browser.dart';
import 'preview_models.dart';
import 'remote_hub.dart';

void main() {
  final view = Uri.base.queryParameters['view'];
  setPreviewTitle(
    view == 'dsh' ? 'DeepSeek Harness · RustDevice' : 'RustDevice Preview',
  );
  runApp(const PreviewApp());
}

const _localId = '900900003';
const _macId = '100100100';
const _ipadId = '100100106';
const _pixelId = '100100101';
const _iphoneId = '100100103';
const _ubuntuId = '100100102';
const _meetingTvId = '100100104';
const _devServerId = '100100105';
const _sampleRemoteId = '100100107';

class _DeviceSeed {
  const _DeviceSeed({
    required this.id,
    required this.name,
    required this.platform,
    this.agentAvailable = false,
  });

  final String id;
  final String name;
  final String platform;
  final bool agentAvailable;
}

const _deviceSeeds = <_DeviceSeed>[
  _DeviceSeed(
    id: _sampleRemoteId,
    name: 'Windows 笔记本',
    platform: 'Windows',
    agentAvailable: true,
  ),
  _DeviceSeed(
    id: '100100108',
    name: 'MacBook Pro',
    platform: 'Mac OS',
    agentAvailable: true,
  ),
  _DeviceSeed(
    id: '100100109',
    name: 'Android 平板',
    platform: 'AndroidTablet',
  ),
  _DeviceSeed(
    id: '100100110',
    name: 'Linux 工作站',
    platform: 'Linux',
  ),
];

T? _firstWhereOrNull<T>(Iterable<T> items, bool Function(T) test) {
  for (final item in items) {
    if (test(item)) return item;
  }
  return null;
}

class PreviewApp extends StatefulWidget {
  const PreviewApp({super.key});

  @override
  State<PreviewApp> createState() => _PreviewAppState();
}

class _PreviewAppState extends State<PreviewApp> {
  static const _primary = Color(0xFF0071FF);

  late final ThemeMode _themeMode;
  late final String _platform;
  late final bool _standaloneDsh;
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  final TextEditingController _idController = TextEditingController();
  late List<BubbleDevice> _devices;
  late List<BubbleLink> _links;
  final Map<String, String> _letters = {
    _macId: 'A',
    _ipadId: 'B',
    _pixelId: 'C',
    _iphoneId: 'D',
    _ubuntuId: 'E',
    _meetingTvId: 'F',
    _devServerId: 'G',
  };
  final Map<String, int> _displayCounts = {
    _macId: 2,
    _ipadId: 1,
    _pixelId: 1,
    _iphoneId: 1,
    _ubuntuId: 1,
    _meetingTvId: 1,
    _devServerId: 1,
  };

  bool _remoteOpen = false;
  String? _managementId;
  String? _remoteInitialScreen;
  bool _remoteInitialSound = false;
  int _remoteSerial = 0;
  bool _dshOpen = false;
  String? _dshDeviceId;
  int _generatedDeviceSerial = 0;

  @override
  void initState() {
    super.initState();
    final query = Uri.base.queryParameters;
    _themeMode = switch (query['theme']) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    _platform = query['platform'] == 'tablet' ? 'tablet' : 'desktop';
    _standaloneDsh = _platform != 'tablet' && query['view'] == 'dsh';
    _devices = _initialDevices();
    _links = _initialLinks();

    if (_platform == 'tablet') {
      _idController.text = query['id'] ?? _sampleRemoteId;
    } else if (query['id'] != null) {
      _idController.text = query['id']!;
    }

    final target = _deviceById(query['target']);
    if (query['view'] == 'remote') {
      _remoteOpen = true;
      _managementId = target == null || target.isCurrent ? null : target.id;
      _remoteInitialScreen = query['screen'];
      _remoteInitialSound = query['sound'] == '1';
      _remoteSerial = 1;
    }

    final dshDevice = _deviceById(query['device']) ??
        _firstWhereOrNull(_devices, (device) => device.agentAvailable);
    _dshDeviceId = dshDevice?.id;
    if (query['view'] == 'dsh' && _platform == 'tablet') {
      _dshOpen = true;
    }
  }

  @override
  void dispose() {
    _idController.dispose();
    super.dispose();
  }

  List<BubbleDevice> _initialDevices() {
    // Bubbles display the connection ID (or an alias) as their name, matching the production
    // RustDesk views; the friendly device label stays as secondary tooltip detail.
    final base = const [
      BubbleDevice(
        id: _localId,
        name: '当前设备',
        platform: 'Windows',
        online: true,
        isCurrent: true,
        details: '900 900 003',
      ),
      BubbleDevice(
        id: _macId,
        name: '客厅 Mac mini',
        platform: 'Mac OS',
        online: true,
        details: '100 100 100',
        agentAvailable: true,
      ),
      BubbleDevice(
        id: _ipadId,
        name: 'iPad Air',
        platform: 'iOS',
        online: true,
        details: '100 100 106',
      ),
      BubbleDevice(
        id: _pixelId,
        name: 'Pixel 9 Pro',
        platform: 'Android',
        online: true,
        isNearby: true,
        details: '100 100 101',
        agentAvailable: true,
      ),
      BubbleDevice(
        id: _iphoneId,
        name: 'iPhone 15',
        platform: 'iOS',
        online: true,
        isNearby: true,
        details: '100 100 103',
      ),
      BubbleDevice(
        id: _ubuntuId,
        name: '书房 Ubuntu',
        platform: 'Linux',
        online: true,
        details: '100 100 102',
      ),
      BubbleDevice(
        id: _meetingTvId,
        name: '会议室电视',
        platform: 'Android',
        online: true,
        details: '100 100 104',
      ),
      BubbleDevice(
        id: _devServerId,
        name: '开发服务器',
        platform: 'Linux',
        online: false,
        details: '100 100 105',
      ),
    ];
    return base
        .map((device) => device.isCurrent
            ? device
            : device.copyWith(name: device.details, details: device.name))
        .toList();
  }

  List<BubbleLink> _initialLinks() {
    return const [
      BubbleLink(
        fromId: _macId,
        toId: _localId,
        mode: BubbleMediaMode.both,
      ),
      BubbleLink(
        fromId: _ipadId,
        toId: _localId,
        mode: BubbleMediaMode.screen,
      ),
      BubbleLink(
        fromId: _pixelId,
        toId: _localId,
        mode: BubbleMediaMode.audio,
        bluetooth: true,
      ),
    ];
  }

  BubbleDevice get _currentDevice =>
      _devices.firstWhere((device) => device.isCurrent);

  BubbleDevice? _deviceById(String? id) {
    if (id == null) return null;
    for (final device in _devices) {
      if (device.id == id || device.id == _normalizeId(id)) return device;
    }
    return null;
  }

  String _normalizeId(String value) => value.replaceAll(RegExp(r'\s+'), '');

  String _formatId(String id) {
    final buffer = StringBuffer();
    for (var i = 0; i < id.length; i += 1) {
      if (i > 0 && i % 3 == 0) buffer.write(' ');
      buffer.write(id[i]);
    }
    return buffer.toString();
  }

  String _letterFor(String id) {
    if (id == _localId) return '本';
    return _letters[id] ?? '?';
  }

  String _nextLetter() {
    final used = _letters.values.toSet();
    for (var code = 65; code <= 90; code += 1) {
      final letter = String.fromCharCode(code);
      if (!used.contains(letter)) return letter;
    }
    return '?';
  }

  int _defaultVolumeFor(BubbleDevice device) {
    if (device.id == _macId) return 72;
    if (device.id == _pixelId) return 46;
    return 62;
  }

  bool _canConnect(BubbleDevice source, BubbleDevice target) {
    if (source.id == target.id) return false;
    if (!source.online || !target.online) return false;
    return true;
  }

  Future<void> _connect(
    BubbleDevice source,
    BubbleDevice target,
    int mode,
  ) async {
    _addOrMergeLink(source, target, mode);
  }

  void _addOrMergeLink(BubbleDevice source, BubbleDevice target, int mode) {
    if (source.id == target.id || mode == 0) return;
    final existingIndex = _links.indexWhere(
      (link) => link.fromId == source.id && link.toId == target.id,
    );
    final bluetooth = mode == BubbleMediaMode.audio && source.isNearby;
    setState(() {
      if (existingIndex >= 0) {
        final existing = _links[existingIndex];
        _links = [..._links]..[existingIndex] = existing.copyWith(
            mode: existing.mode | mode,
            bluetooth: existing.bluetooth || bluetooth,
          );
      } else {
        _links = [
          ..._links,
          BubbleLink(
            fromId: source.id,
            toId: target.id,
            mode: mode,
            bluetooth: bluetooth,
          ),
        ];
      }
    });
  }

  void _removeLinksForDevice(String deviceId) {
    _links = _links
        .where((link) => link.fromId != deviceId && link.toId != deviceId)
        .toList();
  }

  void _showMessage(String message) {
    final messenger = _messengerKey.currentState;
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 1800),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _handleConnectPressed() {
    var normalized = _normalizeId(_idController.text);
    if (normalized.isEmpty) {
      final unusedSeed = _firstWhereOrNull(
        _deviceSeeds,
        (seed) => _deviceById(seed.id) == null,
      );
      if (unusedSeed != null) {
        normalized = unusedSeed.id;
      }
    }
    if (normalized.isEmpty) {
      _generatedDeviceSerial += 1;
      normalized = '200200${_generatedDeviceSerial.toString().padLeft(3, '0')}';
    }
    if (!RegExp(r'^\d+$').hasMatch(normalized)) {
      _showMessage('设备码只能包含数字');
      return;
    }
    if (normalized == _localId) {
      _showMessage('不能连接到当前设备');
      return;
    }

    final existing = _firstWhereOrNull(
      _devices,
      (device) => !device.isCurrent && device.id == normalized,
    );
    if (existing != null) {
      if (!existing.online) {
        _showMessage('${existing.name} 当前离线');
        return;
      }
      _addOrMergeLink(existing, _currentDevice, BubbleMediaMode.both);
      _idController.clear();
      _showMessage('已连接到 ${existing.name}');
      return;
    }

    final seed = _firstWhereOrNull(
      _deviceSeeds,
      (seed) => seed.id == normalized,
    );
    final id = normalized;
    final label = seed?.name ?? '远程设备 ${id.substring(id.length - 4)}';
    final name = _formatId(id);
    final platform = seed?.platform ?? 'Windows';
    final device = BubbleDevice(
      id: id,
      name: name,
      platform: platform,
      online: true,
      details: label,
      agentAvailable: seed?.agentAvailable ?? false,
    );
    setState(() {
      _devices = [..._devices, device];
      _letters[id] = _nextLetter();
      _displayCounts[id] = 1;
      _idController.clear();
    });
    _showMessage('正在连接 $name');
    Future.delayed(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      final connected = _deviceById(id);
      if (connected == null) return;
      _addOrMergeLink(connected, _currentDevice, BubbleMediaMode.both);
    });
  }

  void _handleDeviceTap(BubbleDevice device) {
    if (!device.online) {
      _showMessage('${device.name} 当前离线');
      return;
    }
    setState(() {
      _remoteOpen = true;
      _managementId = device.isCurrent ? null : device.id;
      _remoteInitialScreen = null;
      _remoteInitialSound = false;
      _remoteSerial += 1;
    });
  }

  Future<void> _handleDeviceDoubleTap(
    BubbleDevice device,
    Offset globalPosition,
  ) async {
    if (device.isCurrent) return;
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPosition.dx,
        globalPosition.dy,
        globalPosition.dx,
        globalPosition.dy,
      ),
      items: const [
        PopupMenuItem(value: 'connect', child: Text('连接')),
        PopupMenuItem(value: 'file', child: Text('传输文件')),
        PopupMenuItem(value: 'camera', child: Text('查看摄像头')),
        PopupMenuItem(value: 'terminal', child: Text('终端 (beta)')),
        PopupMenuItem(value: 'approval', child: Text('请求批准')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'rename', child: Text('重命名')),
        PopupMenuItem(value: 'delete', child: Text('删除')),
      ],
    );
    if (!mounted || selected == null) return;
    if (selected == 'connect') {
      _handleDeviceTap(device);
    } else if (selected == 'rename') {
      _showMessage('预览：重命名 ${device.name}');
    } else if (selected == 'delete') {
      _showMessage('预览：删除 ${device.name}');
    } else {
      _showMessage('预览：${device.name} 的原始视图菜单项');
    }
  }

  void _handleAgentTap(BubbleDevice device) {
    if (!device.agentAvailable) return;
    if (_platform == 'tablet') {
      setState(() {
        _dshDeviceId = device.id;
        _dshOpen = true;
      });
      return;
    }
    openPreviewInBrowser(_dshUrl(device));
  }

  String _dshUrl(BubbleDevice device) {
    final query = Uri.base.queryParameters;
    return Uri.base.replace(
      queryParameters: {
        'view': 'dsh',
        'device': device.id,
        if (query['theme'] != null) 'theme': query['theme']!,
      },
    ).toString();
  }

  void _handleToggleSource(BubbleDevice device, int mode, bool enabled) {
    setState(() {
      _devices = [
        for (final item in _devices)
          if (item.id == device.id)
            item.copyWith(
              screenEnabled:
                  mode == BubbleMediaMode.screen ? enabled : item.screenEnabled,
              audioEnabled:
                  mode == BubbleMediaMode.audio ? enabled : item.audioEnabled,
            )
          else
            item,
      ];
      if (!enabled) {
        _links = [
          for (final link in _links)
            if (link.fromId == device.id)
              (link.mode & ~mode) == 0
                  ? null
                  : link.copyWith(mode: link.mode & ~mode)
            else
              link,
        ].whereType<BubbleLink>().toList();
      }
    });
  }

  Future<void> _handleShutdown(BubbleDevice device) async {
    if (device.isCurrent) {
      _showMessage('预览中不执行当前设备的关机操作');
      return;
    }
    if (!device.online) return;
    setState(() {
      _devices = [
        for (final item in _devices)
          if (item.id == device.id) item.copyWith(online: false) else item,
      ];
      _removeLinksForDevice(device.id);
    });
    _showMessage('${device.name} 已关机（模拟）');
  }

  Future<void> _handleRestart(BubbleDevice device) async {
    if (device.isCurrent) {
      _showMessage('预览中不执行当前设备的重启操作');
      return;
    }
    if (!device.online) return;
    setState(() {
      _devices = [
        for (final item in _devices)
          if (item.id == device.id) item.copyWith(online: false) else item,
      ];
      _removeLinksForDevice(device.id);
    });
    _showMessage('${device.name} 正在重启（模拟）');
    Future.delayed(const Duration(milliseconds: 1800), () {
      if (!mounted) return;
      setState(() {
        _devices = [
          for (final item in _devices)
            if (item.id == device.id) item.copyWith(online: true) else item,
        ];
      });
      _showMessage('${device.name} 已重新上线');
    });
  }

  void _closeRemote() {
    setState(() {
      _remoteOpen = false;
      _managementId = null;
      _remoteInitialScreen = null;
      _remoteInitialSound = false;
    });
  }

  void _closeDshSheet() {
    if (!_dshOpen) return;
    setState(() => _dshOpen = false);
  }

  List<PreviewScreen> _screensForCurrent() {
    final sources = <String>{};
    for (final link in _links) {
      if (link.toId == _localId) sources.add(link.fromId);
    }
    final screens = <PreviewScreen>[];
    for (final device in _devices) {
      if (!sources.contains(device.id)) continue;
      final letter = _letterFor(device.id);
      final count = _displayCounts[device.id] ?? 1;
      final connected = device.online &&
          device.sourceEnabled(BubbleMediaMode.screen) &&
          _links.any(
            (link) =>
                link.fromId == device.id &&
                link.toId == _localId &&
                (link.mode & BubbleMediaMode.screen) != 0,
          );
      for (var i = 1; i <= count; i += 1) {
        screens.add(
          PreviewScreen(
            label: '$letter$i',
            deviceId: device.id,
            deviceLetter: letter,
            deviceName: device.name,
            platform: device.platform,
            connected: connected,
          ),
        );
      }
    }
    return screens;
  }

  List<PreviewScreen> _screensForManagement(BubbleDevice target) {
    final letter = _letterFor(target.id);
    final count = _displayCounts[target.id] ?? 1;
    return [
      for (var i = 1; i <= count; i += 1)
        PreviewScreen(
          label: '$letter$i',
          deviceId: target.id,
          deviceLetter: letter,
          deviceName: target.name,
          platform: target.platform,
          connected: false,
          temporary: target.online,
        ),
    ];
  }

  List<PreviewAudioStream> _audioStreamsFor(String receiverId) {
    final sources = <String>{};
    for (final link in _links) {
      if (link.toId == receiverId && (link.mode & BubbleMediaMode.audio) != 0) {
        sources.add(link.fromId);
      }
    }
    final streams = <PreviewAudioStream>[];
    for (final device in _devices) {
      if (!sources.contains(device.id)) continue;
      streams.add(
        PreviewAudioStream(
          deviceId: device.id,
          deviceLetter: _letterFor(device.id),
          deviceName: device.isCurrent ? '当前设备' : device.name,
          volume: _defaultVolumeFor(device),
        ),
      );
    }
    return streams;
  }

  Widget _remoteHub({required BubbleDevice? management}) {
    final target =
        management != null && !management.isCurrent ? management : null;
    final screens =
        target == null ? _screensForCurrent() : _screensForManagement(target);
    final streams = target == null
        ? _audioStreamsFor(_localId)
        : _audioStreamsFor(target.id);
    final isManagement = target != null;
    final title =
        isManagement ? '管理 ${_letterFor(target.id)} · ${target.name}' : '远程控制';
    final subtitle = isManagement ? '临时预览连接 · 不显示连线' : '当前设备';
    final framed = _platform != 'tablet';
    final hub = PreviewRemoteHub(
      key: ValueKey('remote-hub-$_remoteSerial-${target?.id ?? 'current'}'),
      screens: screens,
      streams: streams,
      initialScreenLabel: _remoteInitialScreen,
      soundManagerInitiallyOpen: _remoteInitialSound,
      title: title,
      subtitle: subtitle,
      temporaryPreview: isManagement,
      framed: framed,
      onClose: _closeRemote,
    );
    if (!framed) return hub;
    return Material(
      color: Colors.black.withOpacity(0.58),
      child: Center(
        child: FractionallySizedBox(
          widthFactor: 0.93,
          heightFactor: 0.9,
          child: hub,
        ),
      ),
    );
  }

  Widget _dshSheet() {
    final device = _deviceById(_dshDeviceId) ??
        _firstWhereOrNull(_devices, (device) => device.agentAvailable);
    final name = device == null
        ? 'RustDevice'
        : '${_letterFor(device.id)} · ${device.name}';
    return PreviewDshSheet(
      key: ValueKey(_dshDeviceId ?? name),
      deviceName: name,
      deviceId: device?.id ?? _dshDeviceId ?? 'unknown',
      onClosed: _closeDshSheet,
    );
  }

  Widget _buildStandaloneDsh() {
    final device = _deviceById(_dshDeviceId) ??
        _firstWhereOrNull(_devices, (device) => device.agentAvailable);
    final name = device == null
        ? 'RustDevice'
        : '${_letterFor(device.id)} · ${device.name}';
    return PreviewDshPage(
      deviceName: name,
      deviceId: device?.id ?? _dshDeviceId ?? 'unknown',
    );
  }

  ThemeData _theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: false,
      brightness: brightness,
      fontFamily: 'RustDeviceSans',
      primaryColor: _primary,
      scaffoldBackgroundColor: dark ? const Color(0xFF18191E) : Colors.white,
      cardColor: dark ? const Color(0xFF24252B) : const Color(0xFFEFEFF2),
      dividerColor: dark ? const Color(0xFF34353D) : const Color(0xFFE4E4E8),
      colorScheme: (dark
              ? const ColorScheme.dark(primary: _primary)
              : const ColorScheme.light(primary: _primary))
          .copyWith(
        surface: dark ? const Color(0xFF18191E) : Colors.white,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor:
            dark ? const Color(0xFF2B2E36) : const Color(0xFF1F2937),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontFamily: 'RustDeviceSans',
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = Uri.base.queryParameters;
    final bare = query['bare'] == '1' || query['view'] == 'bare';
    Widget home;
    if (_standaloneDsh) {
      home = Scaffold(
        backgroundColor: const Color(0xFF080D18),
        body: _buildStandaloneDsh(),
      );
    } else {
      final bubbleView = BubbleDevicesView(
        devices: _devices,
        links: _links,
        onConnect: _connect,
        onToggleSource: _handleToggleSource,
        onDeviceTap: _handleDeviceTap,
        onDeviceDoubleTap: _handleDeviceDoubleTap,
        onAgentTap: _handleAgentTap,
        onShutdown: _handleShutdown,
        onRestart: _handleRestart,
        canConnect: _canConnect,
      );
      final Widget base;
      if (bare) {
        base = ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: bubbleView,
        );
      } else if (_platform == 'tablet') {
        base = _TabletShell(
          idController: _idController,
          onConnect: _handleConnectPressed,
          child: bubbleView,
        );
      } else {
        base = _DesktopShell(
          idController: _idController,
          onConnect: _handleConnectPressed,
          child: bubbleView,
        );
      }
      final management =
          _managementId == null ? null : _deviceById(_managementId);
      home = Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            base,
            if (_remoteOpen)
              Positioned.fill(child: _remoteHub(management: management)),
            if (_dshOpen) Positioned.fill(child: _dshSheet()),
          ],
        ),
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _messengerKey,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: _themeMode,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: home,
    );
  }
}

/// The production client keeps its real desktop side panel, connection card, tabs and settings.
/// The preview mirrors those surfaces so only the lower-right device list changes.
class _DesktopShell extends StatelessWidget {
  const _DesktopShell({
    required this.idController,
    required this.onConnect,
    required this.child,
  });

  final TextEditingController idController;
  final VoidCallback onConnect;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final panelWidth = constraints.maxWidth < 1000
            ? (constraints.maxWidth * 0.24).clamp(176.0, 286.0)
            : 286.0;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DesktopPanel(theme: theme, width: panelWidth),
            VerticalDivider(width: 1, thickness: 1, color: theme.dividerColor),
            Expanded(
              child: Column(
                children: [
                  _ConnectCard(
                    theme: theme,
                    idController: idController,
                    onConnect: onConnect,
                  ),
                  Divider(height: 1, thickness: 1, color: theme.dividerColor),
                  _TabStrip(theme: theme),
                  Expanded(child: child),
                  _StatusBar(theme: theme),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TabletShell extends StatelessWidget {
  const _TabletShell({
    required this.idController,
    required this.onConnect,
    required this.child,
  });

  final TextEditingController idController;
  final VoidCallback onConnect;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: Column(
        children: [
          _TabletStatusBar(theme: theme),
          _TabletTitleBar(theme: theme),
          _TabletConnectCard(
            theme: theme,
            idController: idController,
            onConnect: onConnect,
          ),
          _TabStrip(theme: theme),
          Expanded(child: child),
          _TabletBottomNav(theme: theme),
        ],
      ),
    );
  }
}

class _TabletStatusBar extends StatelessWidget {
  const _TabletStatusBar({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final color = theme.textTheme.bodySmall?.color ??
        theme.colorScheme.onSurface.withOpacity(0.72);
    return SizedBox(
      height: 26,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Text(
              '12:39',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            Icon(Icons.wifi_rounded, size: 14, color: color),
            const SizedBox(width: 7),
            Icon(Icons.signal_cellular_alt_rounded, size: 14, color: color),
            const SizedBox(width: 7),
            Icon(Icons.battery_full_rounded, size: 16, color: color),
          ],
        ),
      ),
    );
  }
}

class _TabletTitleBar extends StatelessWidget {
  const _TabletTitleBar({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final color =
        theme.textTheme.titleLarge?.color ?? theme.colorScheme.onSurface;
    return SizedBox(
      height: 46,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 12,
            child: Icon(
              Icons.more_horiz_rounded,
              size: 24,
              color: color.withOpacity(0.86),
            ),
          ),
          Center(
            child: Text(
              'RustDevice',
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 19,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ),
          Positioned(
            right: 14,
            child: Icon(
              Icons.search_rounded,
              size: 22,
              color: color.withOpacity(0.76),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabletConnectCard extends StatelessWidget {
  const _TabletConnectCard({
    required this.theme,
    required this.idController,
    required this.onConnect,
  });

  final ThemeData theme;
  final TextEditingController idController;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final color =
        theme.textTheme.titleLarge?.color ?? theme.colorScheme.onSurface;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '远程 ID',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: color.withOpacity(0.55),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                TextField(
                  controller: idController,
                  keyboardType: TextInputType.number,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => onConnect(),
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: theme.brightness == Brightness.dark
                        ? const Color(0xFF36D4FF)
                        : const Color(0xFF008CFF),
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    hintText: '输入对方 ID',
                    hintStyle: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: color.withOpacity(0.24),
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '清空',
            onPressed: idController.clear,
            icon: Icon(
              Icons.close_rounded,
              size: 20,
              color: color.withOpacity(0.55),
            ),
          ),
          IconButton(
            tooltip: '连接',
            onPressed: onConnect,
            icon: Icon(
              Icons.arrow_forward_rounded,
              size: 23,
              color: color.withOpacity(0.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabletBottomNav extends StatelessWidget {
  const _TabletBottomNav({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final color = theme.iconTheme.color ?? theme.colorScheme.onSurface;
    Widget item(IconData icon, String label, {bool selected = false}) {
      final itemColor = selected ? theme.primaryColor : color.withOpacity(0.55);
      return Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22, color: itemColor),
            const SizedBox(height: 3),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                color: itemColor,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      height: 62,
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          item(Icons.connected_tv_rounded, '连接', selected: true),
          item(Icons.chat_bubble_outline_rounded, '聊天消息'),
          item(Icons.screen_share_rounded, '共享屏幕'),
          item(Icons.settings_rounded, '设置'),
        ],
      ),
    );
  }
}

class _DesktopPanel extends StatelessWidget {
  const _DesktopPanel({required this.theme, required this.width});

  final ThemeData theme;
  final double width;

  @override
  Widget build(BuildContext context) {
    final titleColor =
        theme.textTheme.titleLarge?.color ?? theme.colorScheme.onSurface;
    return Container(
      width: width,
      color: theme.cardColor,
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '你的桌面',
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: 20,
              fontWeight: FontWeight.w500,
              color: titleColor,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '你的桌面可以通过下面的 ID 和密码访问。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: titleColor.withOpacity(0.68),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'ID',
            style: theme.textTheme.bodySmall?.copyWith(
              color: titleColor.withOpacity(0.6),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '1 216 849 617',
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: 19,
              color: titleColor,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '一次性密码',
            style: theme.textTheme.bodySmall?.copyWith(
              color: titleColor.withOpacity(0.6),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'bm7ncs',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: titleColor,
              letterSpacing: 1.2,
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}

class _ConnectCard extends StatelessWidget {
  const _ConnectCard({
    required this.theme,
    required this.idController,
    required this.onConnect,
  });

  final ThemeData theme;
  final TextEditingController idController;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final titleColor =
        theme.textTheme.titleLarge?.color ?? theme.colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 510),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: theme.dividerColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '控制远程桌面',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.help_outline_rounded,
                      size: 16,
                      color: titleColor.withOpacity(0.4),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: idController,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => onConnect(),
                  decoration: InputDecoration(
                    hintText: '输入对方 ID',
                    fillColor: theme.cardColor,
                    filled: true,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ElevatedButton(
                      onPressed: onConnect,
                      child: const Text('连接'),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      onPressed: onConnect,
                      icon: const Icon(Icons.expand_more_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabStrip extends StatelessWidget {
  const _TabStrip({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final color = theme.iconTheme.color ?? theme.colorScheme.onSurface;
    Widget tab(IconData icon, {bool selected = false}) {
      return SizedBox(
        width: 54,
        height: 46,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, size: 23, color: color.withOpacity(selected ? 1 : 0.48)),
            if (selected)
              Positioned(
                bottom: 0,
                left: 10,
                right: 10,
                child: Container(height: 2, color: color),
              ),
          ],
        ),
      );
    }

    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          tab(Icons.history_rounded, selected: true),
          tab(Icons.star_rounded),
          tab(Icons.explore_rounded),
          tab(Icons.group_rounded),
          tab(Icons.devices_rounded),
          const Spacer(),
          Icon(Icons.search_rounded, size: 23, color: color.withOpacity(0.48)),
          const SizedBox(width: 22),
          Icon(Icons.grid_view_rounded,
              size: 22, color: color.withOpacity(0.72)),
          const SizedBox(width: 10),
        ],
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final color =
        theme.textTheme.bodySmall?.color ?? theme.colorScheme.onSurface;
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: Color(0xFF22B573),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '就绪',
            style: theme.textTheme.bodySmall?.copyWith(
              color: color.withOpacity(0.65),
            ),
          ),
        ],
      ),
    );
  }
}
