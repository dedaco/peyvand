import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../services/session_controller.dart';
import '../../ui/widgets/common.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = SessionController.I;
    final t = T.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('تنظیمات')),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: ctrl,
          builder: (context, _) {
            return ListView(
              padding: const EdgeInsets.all(18),
              children: [
                SoftCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _row(
                        t,
                        title: 'نام دستگاه',
                        sub: 'نامی که به دستگاه‌های دیگر نمایش داده می‌شود',
                        value: ctrl.deviceName,
                        onTap: () => _nameDialog(context, ctrl, t),
                      ),
                      Divider(height: 1, color: t.line),
                      _themeSeg(context, ctrl, t),
                      Divider(height: 1, color: t.line),
                      _switchRow(context, ctrl, t),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SoftCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _lockedRow(
                        t,
                        title: 'پروتکل انتقال',
                        sub: 'اتصال رمزنگاری‌شدهٔ جلسه‌ای (ECDH + AES-GCM) روی پورت 2121',
                        value: 'قفل‌شده',
                        icon: Icons.lock_outline_rounded,
                      ),
                      Divider(height: 1, color: t.line),
                      _lockedRow(
                        t,
                        title: 'هات‌اسپات',
                        sub: 'فقط هنگام میزبانی و در نبودِ وای‌فای پیشنهاد می‌شود؛ با پایان جلسه خاموش می‌شود',
                        value: 'خودکار',
                        icon: Icons.wifi_tethering_rounded,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SoftCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _row(
                        t,
                        title: 'پاک کردن تاریخچه',
                        sub: 'همهٔ رکوردهای انتقال حذف می‌شوند',
                        value: '',
                        danger: true,
                        onTap: () => _confirmClear(context, ctrl),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Center(
                  child: Text(
                    'پیوند · نسخهٔ ۰.۱.۰',
                    style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2.withValues(alpha: .8)),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _row(
    T t, {
    required String title,
    required String sub,
    required String value,
    VoidCallback? onTap,
    bool danger = false,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Vazirmatn',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: danger ? t.danger : t.text,
                    ),
                  ),
                  Text(sub, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, height: 1.7, color: t.text2)),
                ],
              ),
            ),
            if (value.isNotEmpty)
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, color: t.text2),
                ),
              ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_left_rounded, size: 18, color: t.text2),
          ],
        ),
      ),
    );
  }

  Widget _lockedRow(T t, {required String title, required String sub, required String value, required IconData icon}) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text)),
                Text(sub, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, height: 1.7, color: t.text2)),
              ],
            ),
          ),
          Icon(icon, size: 15, color: t.text2),
          const SizedBox(width: 6),
          Text(value, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, fontWeight: FontWeight.w700, color: t.text2)),
        ],
      ),
    );
  }

  Widget _themeSeg(BuildContext context, SessionController ctrl, T t) {
    Widget seg(String label, ThemeMode mode) {
      final on = ctrl.themeMode == mode;
      return Expanded(
        child: GestureDetector(
          onTap: () => ctrl.setThemeMode(mode),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: on ? t.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Vazirmatn',
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: on ? t.accentInk : t.text2,
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('ظاهر برنامه', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(13)),
            child: Row(
              children: [
                seg('سیستم', ThemeMode.system),
                seg('روشن', ThemeMode.light),
                seg('تاریک', ThemeMode.dark),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _switchRow(BuildContext context, SessionController ctrl, T t) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ذخیرهٔ خودکار دریافتی‌ها', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text)),
                Text(
                  ctrl.isDesktop ? 'در پوشهٔ Downloads/Peyvand ذخیره می‌شود' : 'در پوشهٔ اختصاصی برنامه (Peyvand) ذخیره می‌شود',
                  style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, height: 1.7, color: t.text2),
                ),
              ],
            ),
          ),
          Switch(value: ctrl.autoSave, onChanged: (v) => ctrl.setAutoSave(v)),
        ],
      ),
    );
  }

  Future<void> _nameDialog(BuildContext context, SessionController ctrl, T t) async {
    final ctl = TextEditingController(text: ctrl.deviceName);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('نام دستگاه'),
        content: TextField(
          controller: ctl,
          maxLength: 30,
          decoration: const InputDecoration(hintText: 'مثلاً «گوشی من — Pixel 7»'),
          style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, color: t.text),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('انصراف')),
          ElevatedButton(
            onPressed: () {
              ctrl.setDeviceName(ctl.text);
              Navigator.of(ctx).pop();
            },
            child: const Text('ذخیره'),
          ),
        ],
      ),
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
}
