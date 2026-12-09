import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../services/session_controller.dart';
import '../../ui/widgets/common.dart';

/// Lists every file received by this device, with the real on-disk path
/// (Download/Peyvand on Android, Downloads\Peyvand on Windows) so nothing
/// stays hidden.
class ReceivedScreen extends StatelessWidget {
  const ReceivedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = SessionController.I;
    final t = T.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('فایل‌های دریافتی')),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: ctrl,
          builder: (context, _) {
            final dir = ctrl.receiveDirPath;
            return ListView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 26),
              children: [
                if (dir.isNotEmpty) _folderCard(context, ctrl, t, dir),
                if (!ctrl.storageOnPublicDir && Platform.isAndroid && ctrl.received.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  InfoBanner(
                    text: 'دسترسی حافظه داده نشده؛ فایل‌ها در حافظهٔ خصوصی اپ ذخیره می‌شوند. با دادن دسترسی، از این به بعد در Download/Peyvand ذخیره می‌شود.',
                    level: MsgLevel.warn,
                    onClose: () {
                      ctrl.ensureStorageAccess().then((_) => ctrl.notifyNow());
                    },
                  ),
                ],
                const SizedBox(height: 10),
                if (ctrl.received.isEmpty)
                  const EmptyHint(
                    'هنوز فایلی دریافت نشده است — فایل‌های گرفته‌شده با مسیر کامل این‌جا فهرست می‌شوند',
                    icon: Icons.download_rounded,
                  )
                else
                  ...ctrl.received.reversed.map((f) => _fileRow(context, ctrl, t, f)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _folderCard(BuildContext context, SessionController ctrl, T t, String dir) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.folder_rounded, size: 17, color: t.accent),
              const SizedBox(width: 8),
              Text(
                'پوشهٔ دریافت',
                style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: dir));
                  ctrl.snack('مسیر پوشه کپی شد');
                },
                icon: const Icon(Icons.copy_rounded, size: 14),
                label: const Text('کپی مسیر'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            dir,
            style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, height: 1.6, color: t.accent),
          ),
        ],
      ),
    );
  }

  Widget _fileRow(BuildContext context, SessionController ctrl, T t, ReceivedFile f) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
              Icon(_iconFor(f.name), size: 16, color: t.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  f.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w700, color: t.text),
                ),
              ),
              Text(
                fmtSize(f.size),
                style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            f.path,
            style: TextStyle(fontFamily: 'monospace', fontSize: 10.5, height: 1.5, color: t.text2),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                '${f.fromName} · ${fa(f.at.hour.toString().padLeft(2, '0'))}:${fa(f.at.minute.toString().padLeft(2, '0'))} · ${fa(f.at.day)} ${_month(f.at.month)}',
                style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 10.5, color: t.text2),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => ctrl.copyReceivedPath(f),
                icon: const Icon(Icons.copy_rounded, size: 13),
                label: const Text('کپی مسیر'),
              ),
              if (ctrl.server != null)
                TextButton(
                  onPressed: () => ctrl.shareBackReceived(f),
                  child: const Text('پخش مجدد'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  IconData _iconFor(String name) {
    final lower = name.toLowerCase();
    if (RegExp(r'\.(png|jpe?g|gif|webp|bmp|svg)$').hasMatch(lower)) {
      return Icons.image_rounded;
    }
    if (RegExp(r'\.(mp4|mkv|avi|mov|webm)$').hasMatch(lower)) {
      return Icons.movie_rounded;
    }
    if (RegExp(r'\.(mp3|wav|ogg|m4a|flac)$').hasMatch(lower)) {
      return Icons.music_note_rounded;
    }
    if (RegExp(r'\.(zip|rar|7z|tar|gz)$').hasMatch(lower)) {
      return Icons.folder_zip_rounded;
    }
    if (RegExp(r'\.(pdf)$').hasMatch(lower)) {
      return Icons.picture_as_pdf_rounded;
    }
    if (RegExp(r'\.(apk|exe|msi|bat)$').hasMatch(lower)) {
      return Icons.android_rounded;
    }
    return Icons.insert_drive_file_rounded;
  }

  String _month(int m) {
    const months = ['فروردین', 'اردیبهشت', 'خرداد', 'تیر', 'مرداد', 'شهریور', 'مهر', 'آبان', 'آذر', 'دی', 'بهمن', 'اسفند'];
    return months[(m - 1).clamp(0, 11)];
  }
}
