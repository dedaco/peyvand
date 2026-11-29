import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../services/session_controller.dart';
import '../../ui/widgets/common.dart';

/// Shared transfer screen — used by both the hosting side and the joining side.
class TransferScreen extends StatelessWidget {
  const TransferScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = SessionController.I;
    final t = T.of(context);
    final isHost = ctrl.server != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('انتقال فایل'),
        actions: [
          AnimatedBuilder(
            animation: ctrl,
            builder: (context, _) {
              final label = isHost
                  ? (ctrl.peers.isEmpty ? 'بدون گیرنده' : '${fa(ctrl.peers.length)} گیرنده')
                  : (ctrl.client?.connected == true ? 'متصل' : 'قطع');
              return Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Center(
                  child: PillChip(
                    label: label,
                    color: (isHost ? ctrl.peers.isNotEmpty : ctrl.client?.connected == true) ? t.accent : t.danger,
                    pulse: isHost ? ctrl.peers.isNotEmpty : ctrl.client?.connected == true,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: ctrl,
          builder: (context, _) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 26),
              children: [
                _connLine(context, ctrl, t, isHost),
                if (ctrl.shareQueue.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  InfoBanner(
                    text: '${ctrl.shareQueue.length} فایل از اشتراک‌گذاری رسید — پس از انتخاب مقصد ارسال می‌شود',
                    onClose: () {
                      ctrl.shareQueue.clear();
                      ctrl.notifyNow();
                    },
                  ),
                ],
                SectionTitle('ارسال'),
                _pickButton(context, ctrl, t, isHost),
                const SizedBox(height: 10),
                ...ctrl.tasks.map((task) => TaskTile(
                      task: task,
                      onCancel: (task.status == TaskStatus.active || task.status == TaskStatus.queued)
                          ? () => ctrl.cancelTask(task)
                          : null,
                    )),
                if (ctrl.tasks.isEmpty)
                  const EmptyHint('هنوز فایلی ارسال نشده است', icon: Icons.upload_rounded),
                if (!isHost && ctrl.remoteShared.isNotEmpty) ...[
                  SectionTitle('فایل‌های میزبان — قابل دریافت'),
                  ...ctrl.remoteShared.map((s) => _remoteRow(context, ctrl, t, s)),
                ],
                SectionTitle('دریافتی‌ها'),
                ..._receivedRows(context, ctrl, t, isHost),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: t.danger,
                    side: BorderSide(color: t.danger.withValues(alpha: .45)),
                  ),
                  onPressed: () async {
                    if (isHost) {
                      await ctrl.endHosting();
                    } else {
                      await ctrl.leaveClientSession();
                    }
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.link_off_rounded, size: 16),
                  label: const Text('پایان اتصال'),
                ),
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    isHost
                        ? 'فایل‌ها مستقیم و رمزنگاری‌شده روی شبکهٔ محلی منتقل می‌شوند'
                        : 'دریافتی‌ها در پوشهٔ Peyvand ذخیره می‌شوند',
                    style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 10.5, color: t.text2.withValues(alpha: .8)),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _connLine(BuildContext context, SessionController ctrl, T t, bool isHost) {
    String text;
    if (isHost) {
      text = ctrl.peers.isEmpty
          ? 'کد میزبانی فعال است — منتظر گیرنده‌ها…'
          : 'متصل به: ${ctrl.peers.map((p) => p.name).join('، ')}';
    } else {
      text = 'میزبان: ${ctrl.serverNameLabel}${ctrl.pendingPayload != null ? ' · ${ctrl.pendingPayload!.ip}' : ''}';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.line),
      ),
      child: Row(
        children: [
          Icon(isHost ? Icons.wifi_tethering_rounded : Icons.link_rounded, size: 16, color: t.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w700, color: t.text),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pickButton(BuildContext context, SessionController ctrl, T t, bool isHost) {
    return Material(
      color: t.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () => ctrl.pickAndAddFiles(),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: t.accent.withValues(alpha: .4), style: BorderStyle.solid),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: t.accent.withValues(alpha: .15), shape: BoxShape.circle),
                child: Icon(Icons.add_rounded, color: t.accent, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'انتخاب فایل‌ها',
                      style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 14, fontWeight: FontWeight.w800, color: t.text),
                    ),
                    Text(
                      isHost ? 'پس از انتخاب، به همهٔ گیرنده‌ها ارسال می‌شود' : 'عکس، ویدیو، سند و… — انتخاب چندتایی',
                      style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, color: t.text2),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _remoteRow(BuildContext context, SessionController ctrl, T t, SharedFile s) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: t.line),
      ),
      child: Row(
        children: [
          Icon(Icons.insert_drive_file_rounded, size: 16, color: t.blue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              s.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w600, color: t.text),
            ),
          ),
          Text(fmtSize(s.size), style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2)),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => ctrl.fetchRemote(s),
            child: const Text('دریافت'),
          ),
        ],
      ),
    );
  }

  List<Widget> _receivedRows(BuildContext context, SessionController ctrl, T t, bool isHost) {
    if (isHost && ctrl.received.isEmpty) {
      return [const EmptyHint('هنوز فایلی دریافت نشده است', icon: Icons.download_rounded)];
    }
    if (!isHost) {
      final recv = ctrl.tasks.where((x) => x.direction == TaskDir.incoming && x.status == TaskStatus.done).toList();
      if (recv.isEmpty) {
        return [const EmptyHint('هنوز فایلی دریافت نشده است', icon: Icons.download_rounded)];
      }
      return recv
          .map((x) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    Icon(Icons.download_done_rounded, size: 16, color: t.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        x.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w600, color: t.text),
                      ),
                    ),
                    Text(fmtSize(x.totalBytes), style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2)),
                  ],
                ),
              ))
          .toList();
    }
    return ctrl.received
        .map((f) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  Icon(Icons.download_done_rounded, size: 16, color: t.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w600, color: t.text),
                        ),
                        Text(
                          'از ${f.fromName} · ${fmtSize(f.size)}',
                          style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => ctrl.shareBackReceived(f),
                    child: const Text('پخش مجدد'),
                  ),
                ],
              ),
            ))
        .toList();
  }
}
