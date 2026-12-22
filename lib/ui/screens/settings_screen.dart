import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_log.dart';
import '../../core/constants.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../services/session_controller.dart';
import '../../ui/widgets/common.dart';
import 'onboarding_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, this.embedded = false});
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
            padding: EdgeInsets.fromLTRB(18, embedded ? 4 : 10, 18, 18),
            children: [
              if (embedded) const PageHeader('تنظیمات'),
              _PermissionsCard(ctrl: ctrl, t: t),
              const SizedBox(height: 12),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مهاجرت از ShareIt و محدودیت هات‌اسپات',
                      style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'روی برخی گوشی‌ها (معمولاً سامسونگ با One UI) سیستم ساخت هات‌اسپات را به داشتن سیم‌کارت و دیتای فعال گره می‌زند؛ به همین دلیل حتی ShareIt هم روی این گوشی‌ها نمی‌تواند هات‌اسپات بسازد — این محدودیت دستگاه است، نه برنامه.\n\n'
                      '«پیوند» از نسخهٔ ۱٫۰٫۴ وقتی هات‌اسپات رد شد، خودکار از Wi‑Fi Direct استفاده می‌کند — همان ترنسپورتی که ShareIt به کار می‌برد — پس روی همین گوشی‌ها هم بدون هات‌اسپات کار می‌کند.\n\n'
                      'هماهنگی مستقیم با خود ShareIt ممکن نیست (پروتکلش اختصاصی و بسته است)، اما مهاجرت ساده است: «پیوند» را روی هر دو دستگاه نصب کنید؛ عادت اتصال همان است و بدون هیچ تنظیمی جابه‌جا می‌شوید.',
                      style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, height: 1.9, color: t.text2),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'گزارش خطایابی',
                      style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'اگر هات‌اسپات، اتصال یا انتقال درست کار نمی‌کند، گزارش اجرای برنامه را کپی یا ذخیره کنید و برای تیم ارسال کنید — گزارش هیچ رمز یا کلیدی در بر ندارد.',
                      style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, height: 1.9, color: t.text2),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: AppLog.dump(version: AppConst.appVersion)));
                              ctrl.snack('گزارش کپی شد — در جایی مانند چت بچسبانید', level: MsgLevel.success);
                            },
                            child: const Text('کپی گزارش'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => ctrl.exportLogToDownloads(),
                            child: const Text('ذخیرهٔ فایل گزارش'),
                          ),
                        ),
                      ],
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
                  'پیوند · نسخهٔ ۰.۷.۰',
                  style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2.withValues(alpha: .8)),
                ),
              ),
            ],
          );
        },
      ),
    );
    if (embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('تنظیمات')),
      body: body,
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

/// Live status of the runtime permissions with one-tap request buttons.
class _PermissionsCard extends StatefulWidget {
  const _PermissionsCard({required this.ctrl, required this.t});
  final SessionController ctrl;
  final T t;

  @override
  State<_PermissionsCard> createState() => _PermissionsCardState();
}

class _PermissionsCardState extends State<_PermissionsCard> {
  Map<String, bool>? _status;

  @override
  void initState() {
    super.initState();
    _audit();
  }

  Future<void> _audit() async {
    final s = await widget.ctrl.permissionAudit();
    if (mounted) setState(() => _status = s);
  }

  Future<void> _request(String key) async {
    await widget.ctrl.requestPermission(key);
    _audit();
  }

  void _openGuide(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OnboardingScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return SoftCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('دسترسی‌ها', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text)),
                      Text(
                        'برای اسکن کد، ساختن هات‌اسپات و ذخیرهٔ فایل‌ها لازم است — برای گرفتن یا بررسی، روی هر ردیف بزنید',
                        style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, height: 1.7, color: t.text2),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _openGuide(context),
                  icon: const Icon(Icons.shield_outlined, size: 14),
                  label: const Text('راهنما'),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: t.line),
          _permRow(t, Icons.photo_camera_rounded, 'دوربین', 'اسکن کد QR میزبان', 'camera'),
          Divider(height: 1, color: t.line),
          _permRow(t, Icons.wifi_tethering_rounded, 'دستگاه‌های نزدیک / موقعیت', 'یافتن شبکه‌ها و ساختن هات‌اسپات', 'network'),
          Divider(height: 1, color: t.line),
          _permRow(t, Icons.folder_rounded, 'حافظهٔ دستگاه', 'ذخیرهٔ دریافتی‌ها در Download/Peyvand', 'storage'),
          Divider(height: 1, color: t.line),
          _permRow(t, Icons.notifications_rounded, 'اعلان‌ها', 'نمایش وضعیت انتقال فایل‌ها', 'notifications'),
        ],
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
    return InkWell(
      onTap: () => _request(key),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 16, color: t.accent),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w700, color: t.text)),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 10.5, color: t.text2)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
            Icon(Icons.chevron_left_rounded, size: 18, color: t.text2),
          ],
        ),
      ),
    );
  }
}
