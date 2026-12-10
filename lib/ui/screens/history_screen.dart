import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../services/session_controller.dart';
import '../../ui/widgets/common.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, this.embedded = false});
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final ctrl = SessionController.I;
    final t = T.of(context);

    final body = SafeArea(
      child: AnimatedBuilder(
        animation: ctrl,
        builder: (context, _) {
          if (ctrl.history.isEmpty) {
            return ListView(
              padding: EdgeInsets.fromLTRB(18, embedded ? 4 : 18, 18, 18),
              children: [
                if (embedded) const PageHeader('تاریخچه'),
                const SizedBox(height: 12),
                const EmptyHint(
                  'هنوز انتقالی انجام نشده است — اولین جلسه را شروع کنید',
                  icon: Icons.history_rounded,
                ),
              ],
            );
          }
          return ListView(
            padding: EdgeInsets.fromLTRB(18, embedded ? 4 : 18, 18, 18),
            children: [
              if (embedded)
                PageHeader(
                  'تاریخچه',
                  trailing: IconButton(
                    tooltip: 'پاک کردن تاریخچه',
                    onPressed: () => _confirmClear(context, ctrl),
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  ),
                ),
              ...ctrl.history.map((h) => _row(context, t, h)),
            ],
          );
        },
      ),
    );
    if (embedded) return body;
    return Scaffold(
      appBar: AppBar(
        title: const Text('تاریخچهٔ انتقال‌ها'),
        actions: [
          if (ctrl.history.isNotEmpty)
            IconButton(
              tooltip: 'پاک کردن تاریخچه',
              onPressed: () => _confirmClear(context, ctrl),
              icon: const Icon(Icons.delete_outline_rounded, size: 20),
            ),
        ],
      ),
      body: body,
    );
  }

  Future<void> _confirmClear(BuildContext context, SessionController ctrl) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('پاک کردن تاریخچه؟'),
        content: const Text('همهٔ رکوردهای انتقال برای همیشه حذف می‌شوند.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('انصراف')),
          ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('پاک کن')),
        ],
      ),
    );
    if (ok == true) ctrl.clearHistory();
  }

  Widget _row(BuildContext context, T t, HistoryEntry h) {
    final (icon, dirText, color) = switch (h.dir) {
      HistDir.send => (Icons.upload_rounded, 'ارسال', t.blue),
      HistDir.recv => (Icons.download_rounded, 'دریافت', t.accent),
      HistDir.both => (Icons.swap_vert_rounded, 'دوطرفه', t.accent),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.line),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: color.withValues(alpha: .14), shape: BoxShape.circle),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  h.device,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w700, color: t.text),
                ),
                Text(
                  '$dirText · ${fa(h.files)} فایل · ${fmtSize(h.bytes)}',
                  style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, color: t.text2),
                ),
              ],
            ),
          ),
          Text(
            '${fa(h.at.day)} ${_month(h.at.month)} · ${fa(h.at.hour.toString().padLeft(2, '0'))}:${fa(h.at.minute.toString().padLeft(2, '0'))}',
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 10.5, color: t.text2),
          ),
        ],
      ),
    );
  }

  String _month(int m) {
    const months = ['فروردین', 'اردیبهشت', 'خرداد', 'تیر', 'مرداد', 'شهریور', 'مهر', 'آبان', 'آذر', 'دی', 'بهمن', 'اسفند'];
    return months[(m - 1).clamp(0, 11)];
  }
}
