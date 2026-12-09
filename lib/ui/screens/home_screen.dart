import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../services/session_controller.dart';
import '../../ui/widgets/common.dart';
import 'host_screen.dart';
import 'join_screen.dart';
import 'history_screen.dart';
import 'received_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = SessionController.I;
    final t = T.of(context);
    return Scaffold(
      body: SafeArea(
        child: AnimatedBuilder(
          animation: ctrl,
          builder: (context, _) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 26),
              children: [
                _Brand(t: t),
                const SizedBox(height: 26),
                RoleCard(
                  title: 'میزبانی',
                  subtitle: 'این گوشی سرور می‌شود؛ گیرنده‌ها با کد وصل می‌شوند',
                  icon: Icons.wifi_tethering_rounded,
                  onTap: () {
                    ctrl.startHosting();
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HostScreen()));
                  },
                ),
                const SizedBox(height: 12),
                RoleCard(
                  title: 'پیوستن',
                  subtitle: 'کد نمایش‌داده‌شده روی گوشی میزبان را اسکن کنید',
                  icon: Icons.qr_code_scanner_rounded,
                  onTap: () {
                    ctrl.startJoining();
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const JoinScreen()));
                  },
                ),
                if (ctrl.shareQueue.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  InfoBanner(
                    text: '${ctrl.shareQueue.length} فایل از اشتراک‌گذاری اندروید رسید — برای ارسال، مقصد را انتخاب کنید',
                    level: MsgLevel.success,
                    onClose: () {
                      ctrl.shareQueue.clear();
                      ctrl.notifyNow();
                    },
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _MiniButton(
                        icon: Icons.history_rounded,
                        label: 'تاریخچه',
                        badge: ctrl.history.isEmpty ? null : ctrl.history.length,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoryScreen())),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MiniButton(
                        icon: Icons.download_rounded,
                        label: 'دریافتی‌ها',
                        badge: ctrl.received.isEmpty ? null : ctrl.received.length,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReceivedScreen())),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MiniButton(
                        icon: Icons.tune_rounded,
                        label: 'تنظیمات',
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.wifi_rounded, size: 14, color: t.text2),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        'هر دو گوشی روی یک وای‌فای، یا گیرنده روی هات‌اسپاتِ میزبان',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, color: t.text2, height: 1.7),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    'انتقال فقط در شبکهٔ محلی انجام می‌شود — بدون اینترنت',
                    style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 10.5, color: t.text2.withValues(alpha: .75)),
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

class _Brand extends StatelessWidget {
  const _Brand({required this.t});
  final T t;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 62,
          height: 62,
          decoration: BoxDecoration(
            color: t.accent,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(color: t.accent.withValues(alpha: .35), blurRadius: 22, offset: const Offset(0, 8)),
            ],
          ),
          child: Icon(Icons.swap_horiz_rounded, color: t.accentInk, size: 30),
        ),
        const SizedBox(height: 12),
        Text(
          'پیوند',
          style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 26, fontWeight: FontWeight.w800, color: t.text),
        ),
        const SizedBox(height: 6),
        Text(
          'انتقال امن فایل بین گوشی‌ها و ویندوز در شبکهٔ محلی —\nبدون اینترنت، بدون کابل، بدون تایپ آدرس',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, height: 1.9, color: t.text2),
        ),
      ],
    );
  }
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.icon, required this.label, required this.onTap, this.badge});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int? badge;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Material(
      color: t.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: t.line),
          ),
          child: Row(
            children: [
              Icon(icon, size: 17, color: t.accent),
              const SizedBox(width: 8),
              Text(label, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, fontWeight: FontWeight.w700, color: t.text)),
              if (badge != null) ...[
                const SizedBox(width: 6),
                Builder(
                  builder: (context) {
                    final b = badge;
                    if (b == null) return const SizedBox.shrink();
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(10)),
                      child: Text(
                        fa(b),
                        style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 10.5, fontWeight: FontWeight.w800, color: t.accentInk),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
