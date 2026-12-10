import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../services/session_controller.dart';
import 'file_icon.dart';

/// Rounded white card used across the app (mockup: .card).
class SoftCard extends StatelessWidget {
  const SoftCard({super.key, required this.child, this.padding, this.onTap});
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Material(
      color: t.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: padding ?? const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: t.line),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Status pill with a colored dot (mockup: .chip / .pill).
class PillChip extends StatelessWidget {
  const PillChip({super.key, required this.label, this.color, this.pulse = false});
  final String label;
  final Color? color;
  final bool pulse;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final c = color ?? t.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: t.surface2,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Dot(color: c, pulse: pulse, size: 8),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Vazirmatn',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: t.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatefulWidget {
  const _Dot({required this.color, this.pulse = false, this.size = 9});
  final Color color;
  final bool pulse;
  final double size;

  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.pulse) {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      );
    }
    return FadeTransition(
      opacity: Tween<double>(begin: 0.35, end: 1).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      ),
    );
  }
}

/// Big role-selection card on home & share screens (mockup: .role).
class RoleCard extends StatelessWidget {
  const RoleCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.iconColor,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Material(
      color: t.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: t.line),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: t.accent.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: iconColor ?? t.accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 15, fontWeight: FontWeight.w700, color: t.text)),
                    const SizedBox(height: 3),
                    Text(subtitle, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12, color: t.text2, height: 1.6)),
                  ],
                ),
              ),
              Icon(Icons.chevron_left, color: t.text2, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// Section title between transfer groups (mockup: .sec-title).
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Row(
        children: [
          Text(
            text,
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, fontWeight: FontWeight.w800, color: t.text2),
          ),
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Big page title used by tab pages inside the app shell (no AppBar there).
class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 4),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 21, fontWeight: FontWeight.w800, color: t.text),
          ),
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Info banner (mockup: .banner).
class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key, required this.text, this.level = MsgLevel.info, this.onClose});
  final String text;
  final MsgLevel level;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final c = switch (level) {
      MsgLevel.success => t.accent,
      MsgLevel.warn => Colors.orange,
      MsgLevel.error => t.danger,
      MsgLevel.info => t.blue,
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.withValues(alpha: .35)),
      ),
      child: Row(
        children: [
          Icon(_levelIcon(level), color: c, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, height: 1.7, color: t.text),
            ),
          ),
          if (onClose != null)
            GestureDetector(
              onTap: onClose,
              child: Icon(Icons.close, size: 16, color: t.text2),
            ),
        ],
      ),
    );
  }

  static IconData _levelIcon(MsgLevel l) {
    switch (l) {
      case MsgLevel.success:
        return Icons.check_circle_outline;
      case MsgLevel.warn:
        return Icons.warning_amber_outlined;
      case MsgLevel.error:
        return Icons.error_outline;
      case MsgLevel.info:
        return Icons.info_outline;
    }
  }
}

/// One transfer task row with progress (mockup: .frow).
class TaskTile extends StatelessWidget {
  const TaskTile({super.key, required this.task, this.onCancel});
  final TransferTask task;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final out = task.direction == TaskDir.outgoing;
    final active = task.status == TaskStatus.active || task.status == TaskStatus.queued;
    Color statusColor = t.accent;
    String statusText = 'در حال انتقال';
    switch (task.status) {
      case TaskStatus.done:
        statusText = 'کامل شد';
        break;
      case TaskStatus.failed:
        statusText = task.error ?? 'ناموفق';
        statusColor = t.danger;
        break;
      case TaskStatus.canceled:
        statusText = 'لغو شد';
        statusColor = t.text2;
        break;
      case TaskStatus.queued:
        statusText = 'در صف';
        statusColor = t.text2;
        break;
      default:
        break;
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // icon follows the file type, direction is marked separately
              FileTypeIcon(name: task.fileName),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  task.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, fontWeight: FontWeight.w700, color: t.text),
                ),
              ),
              Icon(out ? Icons.upload_rounded : Icons.download_rounded, size: 15, color: out ? t.blue : t.accent),
              if (active && onCancel != null) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: onCancel,
                  child: Icon(Icons.close, size: 15, color: t.text2),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                '${task.peerName} · ${fmtSize(task.doneBytes)} از ${fmtSize(task.totalBytes)}',
                style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2),
              ),
              const Spacer(),
              if (active && task.speedBps > 0)
                Text(
                  fmtSpeed(task.speedBps),
                  style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2),
                ),
              if (!active) ...[
                const SizedBox(width: 8),
                Text(statusText, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, fontWeight: FontWeight.w700, color: statusColor)),
              ],
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: task.progress,
              minHeight: 5,
              backgroundColor: t.surface2,
              valueColor: AlwaysStoppedAnimation<Color>(task.status == TaskStatus.failed ? t.danger : t.accent),
            ),
          ),
        ],
      ),
    );
  }
}

/// Connected-device row (mockup: .dev-row).
class DeviceTile extends StatelessWidget {
  const DeviceTile({
    super.key,
    required this.name,
    required this.subtitle,
    required this.index,
    this.trailing,
  });
  final String name;
  final String subtitle;
  final int index;
  final Widget? trailing;

  static const List<Color> avatarColors = <Color>[
    Color(0xFFFFAB76),
    Color(0xFF5AA9FF),
    Color(0xFFFFB74D),
    Color(0xFFA78BFA),
  ];

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: t.surface2,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: avatarColors[index % avatarColors.length].withValues(alpha: .25),
              shape: BoxShape.circle,
            ),
            child: Text(
              name.isNotEmpty ? name.characters.first : '؟',
              style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 14, fontWeight: FontWeight.w800, color: t.text),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w700, color: t.text)),
                Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, color: t.text2)),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Small empty-state hint (mockup: .empty-sm).
class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key, this.icon});
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 14),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: t.surface2.withValues(alpha: .5),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: t.line.withValues(alpha: .6)),
      ),
      child: Column(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 22, color: t.text2),
            const SizedBox(height: 8),
          ],
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, color: t.text2, height: 1.7),
          ),
        ],
      ),
    );
  }
}

/// Copyable session/hotspot password row (mockup: .pass-row).
class PassRow extends StatelessWidget {
  const PassRow({super.key, required this.label, required this.value, this.note, this.onCopied});
  final String label;
  final String value;
  final String? note;
  final VoidCallback? onCopied;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2)),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      fontFamily: 'Vazirmatn',
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: t.accent,
                      letterSpacing: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: value));
                if (onCopied != null) onCopied!();
              },
              icon: Icon(Icons.copy_rounded, size: 14, color: t.accent),
              label: const Text('کپی'),
            ),
          ],
        ),
        if (note != null)
          Text(
            note!,
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 10.5, height: 1.7, color: t.text2),
          ),
      ],
    );
  }
}

/// Spinning indicator used inside rows (mockup: .spin-sm).
class SmallSpinner extends StatelessWidget {
  const SmallSpinner({super.key, this.size = 14});
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(strokeWidth: 2, color: t.accent),
    );
  }
}

/// Full-screen snack bridge: shows the controller's latest message once.
class SnackBridge extends StatefulWidget {
  const SnackBridge({super.key, required this.child});
  final Widget child;

  @override
  State<SnackBridge> createState() => _SnackBridgeState();
}

class _SnackBridgeState extends State<SnackBridge> {
  String _lastShown = '';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: SessionController.I,
      builder: (context, child) {
        final snack = SessionController.I.lastSnack;
        if (snack != null && snack.id != _lastShown) {
          _lastShown = snack.id;
          WidgetsBinding.instance.addPostFrameCallback((_) => _show(snack));
        }
        return child!;
      },
      child: widget.child,
    );
  }

  void _show(ScenarioMsg m) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final t = T.of(context);
    final c = switch (m.level) {
      MsgLevel.success => t.accent,
      MsgLevel.warn => Colors.orange,
      MsgLevel.error => t.danger,
      MsgLevel.info => t.blue,
    };
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        backgroundColor: t.surface2,
        content: Row(
          children: [
            Icon(_icon(m.level), color: c, size: 17),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                m.text,
                style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w600, color: t.text),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static IconData _icon(MsgLevel l) {
    switch (l) {
      case MsgLevel.success:
        return Icons.check_circle_outline;
      case MsgLevel.warn:
        return Icons.warning_amber_outlined;
      case MsgLevel.error:
        return Icons.error_outline;
      case MsgLevel.info:
        return Icons.info_outline;
    }
  }
}
