import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../services/session_controller.dart';
import '../../ui/widgets/common.dart';
import '../../ui/widgets/file_icon.dart';
import 'host_screen.dart';
import 'join_screen.dart';

/// Landing screen when files arrive via Android's system Share sheet.
class ShareScreen extends StatelessWidget {
  const ShareScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = SessionController.I;
    final t = T.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('ارسال با پیوند'),
        actions: [
          IconButton(
            tooltip: 'انصراف',
            onPressed: () {
              ctrl.shareQueue.clear();
              ctrl.notifyNow();
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      ),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: ctrl,
          builder: (context, _) {
            if (ctrl.shareQueue.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  const InfoBanner(
                    text: 'فایلی برای ارسال وجود ندارد — از اپ دیگر «اشتراک‌گذاری» را بزنید و پیوند را انتخاب کنید',
                  ),
                  const SizedBox(height: 16),
                  RoleCard(
                    title: 'گیرنده با کد',
                    subtitle: 'کد گوشی گیرنده را اسکن کنید و فایل‌ها را بفرستید',
                    icon: Icons.qr_code_scanner_rounded,
                    onTap: () {
                      ctrl.startJoining();
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const JoinScreen()));
                    },
                  ),
                ],
              );
            }
            return ListView(
              padding: const EdgeInsets.all(18),
              children: [
                InfoBanner(
                  text: 'از اشتراک‌گذاری اندروید رسید — آمادهٔ ارسال',
                  level: MsgLevel.success,
                  onClose: () {
                    ctrl.shareQueue.clear();
                    ctrl.notifyNow();
                  },
                ),
                const SizedBox(height: 12),
                ...ctrl.shareQueue.map((p) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: t.surface,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: t.line),
                      ),
                      child: Row(
                        children: [
                          FileTypeIcon(name: p.split('/').last, size: 30),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              p.split('/').last,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w600, color: t.text),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              ctrl.shareQueue.remove(p);
                              ctrl.notifyNow();
                            },
                            icon: Icon(Icons.close_rounded, size: 15, color: t.text2),
                          ),
                        ],
                      ),
                    )),
                const SectionTitle('ارسال به کجا؟'),
                RoleCard(
                  title: 'گیرنده با کد',
                  subtitle: 'کد گوشی گیرنده را اسکن کنید و همین فایل‌ها را بفرستید',
                  icon: Icons.qr_code_scanner_rounded,
                  onTap: () {
                    ctrl.startJoining();
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const JoinScreen()));
                  },
                ),
                const SizedBox(height: 12),
                RoleCard(
                  title: 'میزبانی و پخش گروهی',
                  subtitle: 'این گوشی سرور می‌شود؛ هرچند گیرنده هم‌زمان بگیرند',
                  icon: Icons.wifi_tethering_rounded,
                  onTap: () {
                    ctrl.startHosting();
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HostScreen()));
                  },
                ),
                const SizedBox(height: 14),
                Center(
                  child: Text(
                    'دکمهٔ «اشتراک‌گذاری» اندروید در هر اپی، فایل‌ها را مستقیم به پیوند می‌فرستد و همین صفحه باز می‌شود.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 10.5, height: 1.8, color: t.text2.withValues(alpha: .85)),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
