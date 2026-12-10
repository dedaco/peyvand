import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../services/session_controller.dart';
import '../../ui/widgets/common.dart';

/// First-launch guided permission flow (Feature: راهنمای مجوزها). Explains
/// what each permission is for, requests them in one tap, and shows live
/// status chips. Also reachable from Settings as a review guide.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  Map<String, bool>? _status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _audit();
  }

  Future<void> _audit() async {
    final s = await SessionController.I.permissionAudit();
    if (mounted) setState(() => _status = s);
  }

  Future<void> _grantAll() async {
    setState(() => _busy = true);
    final s = await SessionController.I.requestAllPermissions();
    if (mounted) {
      setState(() {
        _status = s;
        _busy = false;
      });
    }
  }

  Future<void> _grantOne(String key) async {
    await SessionController.I.requestPermission(key);
    _audit();
  }

  void _finish(BuildContext context) {
    SessionController.I.completeOnboarding();
    // when pushed from Settings, go back; as the root screen the AnimatedBuilder
    // in the root picker swaps to the app shell automatically
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('اجازه‌های لازم'),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => _finish(context),
            child: const Text('شروع'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 26),
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: t.accent,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(Icons.swap_horiz_rounded, color: t.accentInk, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'به پیوند خوش آمدید',
                        style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 17, fontWeight: FontWeight.w800, color: t.text),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'قبل از اولین انتقال، دسترسی‌های لازم را یک‌جا بگیرید',
                        style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, color: t.text2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _permRow(
              t,
              Icons.photo_camera_rounded,
              'دوربین',
              'فقط برای اسکن کد QR گوشی میزبان — بدون آن امکان اسکن نیست',
              'camera',
            ),
            _permRow(
              t,
              Icons.wifi_tethering_rounded,
              'دستگاه‌های نزدیک یا موقعیت مکانی',
              'برای یافتن شبکه‌های وای‌فای و ساختن هات‌اسپات موقت؛ هیچ موقعیتی ثبت یا ارسال نمی‌شود',
              'network',
            ),
            _permRow(
              t,
              Icons.folder_rounded,
              'حافظهٔ دستگاه',
              'برای ذخیرهٔ فایل‌های دریافتی در پوشهٔ Download/Peyvand',
              'storage',
            ),
            _permRow(
              t,
              Icons.notifications_rounded,
              'اعلان‌ها',
              'نمایش وضعیت ارسال و دریافت فایل‌ها (اندروید ۱۳ به بالا)',
              'notifications',
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _busy ? null : _grantAll,
              icon: _busy
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: t.accentInk),
                    )
                  : const Icon(Icons.verified_user_rounded, size: 17),
              label: Text(_busy ? 'در حال درخواست دسترسی‌ها…' : 'اجازه می‌دهم'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy ? null : () => _finish(context),
              child: const Text('شروع پیوند'),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: _busy ? null : () => _finish(context),
                child: const Text('فعلاً نه — بعداً از تنظیمات'),
              ),
            ),
            const SizedBox(height: 6),
            Center(
              child: Text(
                'انتقال فقط روی شبکهٔ محلی انجام می‌شود و فایل‌ها رمزنگاری‌شده جابه‌جا می‌شوند.',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 10.5, height: 1.7, color: t.text2.withValues(alpha: .8)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _permRow(T t, IconData icon, String title, String sub, String key) {
    final st = _status;
    Widget trailing;
    if (st == null) {
      trailing = const SmallSpinner(size: 14);
    } else {
      final granted = st[key] ?? false;
      trailing = PillChip(label: granted ? 'دارد' : 'ندارد', color: granted ? t.accent : t.danger);
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.line),
      ),
      child: InkWell(
        onTap: () => _grantOne(key),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: t.accent.withValues(alpha: .13), borderRadius: BorderRadius.circular(11)),
                child: Icon(icon, size: 18, color: t.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w700, color: t.text)),
                    Text(sub, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 10.5, height: 1.6, color: t.text2)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing,
              Icon(Icons.chevron_left_rounded, size: 18, color: t.text2),
            ],
          ),
        ),
      ),
    );
  }
}
