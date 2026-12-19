import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'rustdevice_bluetooth.dart';

/// Ask the user to move a nearby sound-only stream to a local Bluetooth audio endpoint.
///
/// Shared by the bubble view and the original grid/tile/list views. The caller has already
/// determined that the remote device is nearby and that the requested mode is sound-only.
Future<bool> offerRustDeviceBluetooth(
  BuildContext context, {
  required String remoteName,
}) async {
  final accepted = await showDialog<bool>(
    context: context,
    builder: (context) {
      final zh = _zh(context);
      return AlertDialog(
        icon: const Icon(
          Icons.bluetooth_rounded,
          size: 32,
          color: Color(0xFF7C5CFF),
        ),
        title: Text(zh ? '改用蓝牙音频？' : 'Use Bluetooth audio?'),
        content: Text(
          zh
              ? '“$remoteName”就在附近。是否让它的单路声音通过本机蓝牙音频设备播放？\n\nRustDevice 接下来会向系统请求蓝牙权限。'
              : '“$remoteName” is nearby. Play its sound-only stream through a local Bluetooth audio device?\n\nRustDevice will ask for Bluetooth permission next.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(zh ? '继续 Wi-Fi' : 'Keep Wi-Fi'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.bluetooth_audio_rounded, size: 18),
            label: Text(zh ? '使用蓝牙' : 'Use Bluetooth'),
          ),
        ],
      );
    },
  );
  if (accepted != true || !context.mounted) return false;

  final granted = await RustDeviceBluetooth.requestPermission();
  if (!context.mounted) return false;
  if (!granted) {
    _showMessage(
      context,
      _zh(context)
          ? '未获得蓝牙权限，继续使用网络音频。'
          : 'Bluetooth permission was not granted. Continuing with network audio.',
    );
    return false;
  }

  final prepared = await RustDeviceBluetooth.prepare();
  if (!context.mounted) return false;
  if (prepared.ok) {
    _showBluetoothMessage(context, prepared.device);
    return true;
  }
  if (!kIsWeb &&
      defaultTargetPlatform != TargetPlatform.android &&
      prepared.outputs.isNotEmpty) {
    // Some systems (notably Windows) name a Bluetooth headset without a "Bluetooth" marker.
    // Let the user identify the endpoint after they asked for the hand-off.
    final selected = await _pickBluetoothOutput(context, prepared.outputs);
    if (!context.mounted) return false;
    if (selected != null && await RustDeviceBluetooth.useOutput(selected)) {
      _showBluetoothMessage(context, selected);
      return true;
    }
  }
  _showBluetoothSetupMessage(context);
  return false;
}

Future<String?> _pickBluetoothOutput(
  BuildContext context,
  List<String> outputs,
) {
  final zh = _zh(context);
  return showDialog<String>(
    context: context,
    builder: (context) {
      return AlertDialog(
        icon: const Icon(
          Icons.speaker_group_rounded,
          size: 30,
          color: Color(0xFF7C5CFF),
        ),
        title: Text(zh ? '选择蓝牙音频输出' : 'Choose Bluetooth audio output'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                zh
                    ? 'RustDevice 未能自动识别蓝牙端点。请选择蓝牙耳机或音箱对应的输出。'
                    : 'RustDevice could not identify the Bluetooth endpoint automatically. Choose the output for your Bluetooth headset or speaker.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 300),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: outputs.length,
                  itemBuilder: (context, index) {
                    final name = outputs[index];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.volume_up_rounded, size: 20),
                      title: Text(name),
                      onTap: () => Navigator.of(context).pop(name),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              unawaited(RustDeviceBluetooth.openSettings());
              Navigator.of(context).pop();
            },
            child: Text(zh ? '蓝牙设置' : 'Bluetooth settings'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(zh ? '取消' : 'Cancel'),
          ),
        ],
      );
    },
  );
}

void _showBluetoothMessage(BuildContext context, String? device) {
  _showMessage(
    context,
    _zh(context)
        ? '蓝牙音频已启用${device == null || device.isEmpty ? '' : '：$device'}'
        : 'Bluetooth audio enabled${device == null || device.isEmpty ? '' : ': $device'}',
  );
}

void _showBluetoothSetupMessage(BuildContext context) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final zh = _zh(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(zh
        ? '尚未找到可用的蓝牙音频设备。请先在系统设置中连接蓝牙耳机或音箱，再重新拖一次。'
        : 'No Bluetooth audio device is available yet. Connect one in the system settings, then drop again.'),
    action: SnackBarAction(
      label: zh ? '蓝牙设置' : 'Bluetooth settings',
      onPressed: () {
        unawaited(RustDeviceBluetooth.openSettings());
      },
    ),
  ));
}

void _showMessage(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(content: Text(message)));
}

bool _zh(BuildContext context) =>
    Localizations.maybeLocaleOf(context)?.languageCode == 'zh';
