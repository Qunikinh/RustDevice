import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/rustdevice_media.dart';
import 'package:flutter_hbb/utils/rustdevice_original_connection.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:rustdevice_bubble/rustdevice_bubble.dart';

/// A square channel control used by the classic grid / tile / list views.
///
/// It mirrors the round satellite buttons of the bubble view: tap connects that single channel,
/// dragging drops the channel onto another device. The original views deliberately do not paint
/// connection lines.
class RustDeviceSquareChannelButton extends StatelessWidget {
  const RustDeviceSquareChannelButton({
    super.key,
    required this.mode,
    required this.icon,
    this.size = 24,
    this.tooltip,
    this.onTap,
    this.dragData,
  });

  final int mode;
  final IconData icon;
  final double size;
  final String? tooltip;
  final VoidCallback? onTap;
  final RustDevicePeerDrag? dragData;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = mode == RustDeviceMediaMode.screen
        ? BubblePalette.screenColor
        : BubblePalette.audioColor;
    final fill = base.withOpacity(dark ? 0.24 : 0.14);
    final border = base.withOpacity(dark ? 0.50 : 0.34);
    final iconColor = dark ? base : Color.lerp(base, Colors.black, 0.28)!;
    final visual = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(size * 0.22),
        border: Border.all(color: border, width: 1),
      ),
      child: Icon(icon, size: size * 0.62, color: iconColor),
    );

    Widget child = MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Tooltip(
          message: tooltip ?? '',
          waitDuration: const Duration(milliseconds: 450),
          child: visual,
        ),
      ),
    );

    if (dragData != null) {
      final feedback = Material(
        color: Colors.transparent,
        child: Container(
          width: size + 6,
          height: size + 6,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular((size + 6) * 0.22),
            border: Border.all(color: border, width: 1),
            boxShadow: [
              BoxShadow(
                color: base.withOpacity(0.35),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(icon, size: (size + 6) * 0.62, color: iconColor),
        ),
      );
      child = Draggable<RustDevicePeerDrag>(
        data: dragData!,
        feedback: feedback,
        childWhenDragging: Opacity(opacity: 0.35, child: visual),
        child: child,
      );
    }
    return child;
  }
}

/// A compact "current device" row shown above the classic peer list.
///
/// The bubble view has a current-device bubble; the original three views need a local endpoint as
/// well so drag-to-connect has a valid target. Dropping a remote channel button here connects that
/// remote's channel to this machine. Its own square buttons can be dragged onto remote cards.
class RustDeviceCurrentDeviceBar extends StatelessWidget {
  const RustDeviceCurrentDeviceBar({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = RustDeviceOriginalConnection.instance;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final zh = Localizations.maybeLocaleOf(context)?.languageCode == 'zh';
    final titleColor =
        theme.textTheme.titleLarge?.color ?? theme.colorScheme.onSurface;
    final label = zh ? '当前设备' : 'This device';
    final openHub =
        isDesktop ? () => unawaited(rustDeskWinManager.showRemoteHub()) : null;

    Widget localChannelButton(int mode, IconData icon, String tip) {
      return RustDeviceSquareChannelButton(
        mode: mode,
        icon: icon,
        tooltip: tip,
        onTap: () => controller.showDragToDeviceHint(context),
        dragData: RustDevicePeerDrag(
          id: controller.localId,
          name: controller.localName,
          isCurrent: true,
          mode: mode,
        ),
      );
    }

    return DragTarget<RustDevicePeerDrag>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (details) {
        final data = details.data;
        if (data.isCurrent || data.start == null) return;
        unawaited(controller.connectRemote(
          context: context,
          remoteId: data.id,
          remoteName: data.name,
          mode: data.mode,
          start: data.start!,
        ));
      },
      builder: (context, candidates, rejected) {
        final hasRemote =
            candidates.any((data) => data != null && !data.isCurrent);
        final hasLocal =
            candidates.any((data) => data != null && data.isCurrent);
        final borderColor = hasRemote
            ? theme.colorScheme.primary
            : hasLocal
                ? theme.colorScheme.error
                : theme.dividerColor;
        final background = hasRemote
            ? theme.colorScheme.primary.withOpacity(dark ? 0.12 : 0.06)
            : Colors.transparent;

        final iconBlock = InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: openHub,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: BubblePalette.rustDeskSeedColor(
                '${controller.localId}${controller.localPlatform}',
              ),
              borderRadius: BorderRadius.circular(4),
            ),
            alignment: Alignment.center,
            child: getPlatformImage(
              rustDevicePlatformIconKey(
                controller.localPlatform,
                isTablet: isAndroid &&
                    MediaQuery.maybeSizeOf(context)?.shortestSide != null &&
                    MediaQuery.sizeOf(context).shortestSide >= 600,
              ),
              size: 21,
            ),
          ),
        );

        final labelWidget = Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: openHub,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                    ),
                  ),
                  if (controller.localId.isNotEmpty)
                    Text(
                      controller.localId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: titleColor.withOpacity(0.55),
                        height: 1.2,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );

        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: background,
              border: Border(
                bottom: BorderSide(
                    color: borderColor, width: hasRemote || hasLocal ? 2 : 1),
              ),
            ),
            child: Row(
              children: [
                iconBlock,
                labelWidget,
                localChannelButton(
                  RustDeviceMediaMode.screen,
                  Icons.monitor_rounded,
                  zh ? '拖动到设备以仅连接屏幕' : 'Drag onto a device for screen only',
                ),
                const SizedBox(width: 4),
                localChannelButton(
                  RustDeviceMediaMode.audio,
                  Icons.volume_up_rounded,
                  zh ? '拖动到设备以仅连接声音' : 'Drag onto a device for sound only',
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        );
      },
    );
  }
}
