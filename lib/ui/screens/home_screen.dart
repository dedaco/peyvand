import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../services/session_controller.dart';
import '../../ui/widgets/common.dart';
import 'host_screen.dart';
import 'join_screen.dart';

/// Home tab of the app shell — role selection (host/join). History,
/// received files and settings live in the shell's other tabs.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.embedded = false});
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final ctrl = SessionController.I;
    final t = T.of(context);
    final body = SafeArea(
      child: AnimatedBuilder(
        animation: ctrl,
        builder: (context, _) {
          return ListView(
            padding: EdgeInsets.fromLTRB(20, embedded ? 6 : 22, 20, 26),
            children: [
              _Brand(t: t),
              const SizedBox(height: 26),
              RoleCard(
                title: 'میزبانی',
                subtitle: 'این گوشی سرور می‌شود؛ گیرنده‌ها با کد وصل می‌شوند',
                icon: Icons.wifi_tethering_rounded,
                onTap: () async {
                  final nav = Navigator.of(context);
                  // role-aware permissions: nearby + notifications (no camera)
                  await ctrl.ensureRolePermissions(host: true);
                  ctrl.startHosting();
                  nav.push(MaterialPageRoute(builder: (_) => const HostScreen()));
                },
              ),
              const SizedBox(height: 12),
              RoleCard(
                title: 'پیوستن',
                subtitle: 'کد نمایش‌داده‌شده روی گوشی میزبان را اسکن کنید',
                icon: Icons.qr_code_scanner_rounded,
                onTap: () async {
                  final nav = Navigator.of(context);
                  // role-aware permissions: nearby + notifications + camera
                  await ctrl.ensureRolePermissions(host: false);
                  ctrl.startJoining();
                  nav.push(MaterialPageRoute(builder: (_) => const JoinScreen()));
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
    );
    if (embedded) return body;
    return Scaffold(body: body);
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
