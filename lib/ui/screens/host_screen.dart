import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../services/session_controller.dart';
import '../../ui/widgets/common.dart';
import '../../ui/widgets/file_icon.dart';
import 'received_screen.dart';

class HostScreen extends StatefulWidget {
  const HostScreen({super.key});

  @override
  State<HostScreen> createState() => _HostScreenState();
}

class _HostScreenState extends State<HostScreen> {
  bool _askedHotspot = false;
  final _ssidCtl = TextEditingController();
  final _passCtl = TextEditingController();

  @override
  void dispose() {
    _ssidCtl.dispose();
    _passCtl.dispose();
    super.dispose();
  }

  void _maybeAskHotspot(SessionController ctrl) {
    if (ctrl.hostPhase != HostPhase.waitingHotspot || _askedHotspot) return;
    _askedHotspot = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _showHotspotDialog(context, ctrl));
  }

  Future<void> _showHotspotDialog(BuildContext context, SessionController ctrl) async {
    final t = T.of(context);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.wifi_tethering_rounded, color: t.accent, size: 20),
            const SizedBox(width: 8),
            const Text('اجازهٔ فعال‌سازی هات‌اسپات'),
          ],
        ),
        content: Text(
          'وای‌فای مشترکی پیدا نشد؛ «پیوند» می‌تواند خودش یک اکسس‌پوینت موقت بسازد تا گیرنده‌ها به آن وصل شوند (نیازی به اینترنت ندارد).\n\nاندروید ممکن است دسترسی «دستگاه‌های نزدیک/موقعیت مکانی» بخواهد — اجازه بدهید. اگر گوشی اجازه ندهد، تنظیمات وای‌فای باز می‌شود تا هات‌اسپات را دستی روشن کنید. پس از شناسایی شبکه، میزبانی به‌طور خودکار ادامه پیدا می‌کند.',
          style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, height: 1.9, color: t.text),
        ),
        actions: [
          TextButton(
            onPressed: () {
              ctrl.denyHotspot();
              Navigator.of(ctx).pop();
            },
            child: Text('رد', style: TextStyle(color: t.text2)),
          ),
          ElevatedButton(
            onPressed: () {
              ctrl.allowHotspot();
              Navigator.of(ctx).pop();
            },
            child: const Text('اجازه می‌دهم'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = SessionController.I;
    final t = T.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('میزبانی'),
        actions: [
          AnimatedBuilder(
            animation: ctrl,
            builder: (context, _) {
              final live = ctrl.hostPhase == HostPhase.wifi || ctrl.hostPhase == HostPhase.hotspot;
              return Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Center(
                  child: PillChip(
                    label: live
                        ? (ctrl.peers.isEmpty ? 'آماده' : '${fa(ctrl.peers.length)} متصل')
                        : _phaseLabel(ctrl.hostPhase),
                    color: ctrl.hostPhase == HostPhase.denied || ctrl.hostPhase == HostPhase.noNetwork
                        ? t.danger
                        : t.accent,
                    pulse: live,
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'پایان جلسه',
            onPressed: ctrl.server == null
                ? null
                : () async {
                    final ok = await _confirmClose(context);
                    if (ok == true) await ctrl.endHosting();
                  },
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      ),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: ctrl,
          builder: (context, _) {
            _maybeAskHotspot(ctrl);
            return ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 100),
              children: [
                _netCard(context, ctrl),
                const SizedBox(height: 14),
                if (ctrl.hostPhase == HostPhase.wifi || ctrl.hostPhase == HostPhase.hotspot) _qrCard(context, ctrl),
                if (ctrl.hostPhase == HostPhase.hotspot) _hotspotInputs(context, ctrl),
                const SizedBox(height: 6),
                _devicesCard(context, ctrl),
                if (ctrl.received.isNotEmpty) _receivedCard(context, ctrl),
                if (ctrl.server != null && ctrl.server!.shared.isNotEmpty) _sharedCard(context, ctrl),
              ],
            );
          },
        ),
      ),
      bottomSheet: AnimatedBuilder(
        animation: ctrl,
        builder: (context, _) {
          final enabled = ctrl.peers.isNotEmpty && ctrl.server != null;
          return Container(
            color: t.bg,
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
            child: ElevatedButton.icon(
              onPressed: enabled ? () => ctrl.hostSendFlow() : null,
              icon: const Icon(Icons.send_rounded, size: 17),
              label: Text(enabled ? 'ارسال فایل به ${fa(ctrl.peers.length)} گیرنده' : 'ارسال فایل به گیرنده‌ها'),
            ),
          );
        },
      ),
    );
  }

  String _phaseLabel(HostPhase p) {
    switch (p) {
      case HostPhase.checking:
        return 'بررسی';
      case HostPhase.waitingWifi:
        return 'وای‌فای';
      case HostPhase.waitingLocation:
        return 'موقعیت';
      case HostPhase.waitingHotspot:
      case HostPhase.enablingHotspot:
        return 'هات‌اسپات';
      case HostPhase.denied:
        return 'متوقف';
      case HostPhase.noNetwork:
        return 'بدون شبکه';
      default:
        return 'آماده';
    }
  }

  Future<bool?> _confirmClose(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('پایان جلسه؟'),
        content: const Text('همهٔ اتصال‌ها بسته می‌شوند و کد فعلی باطل خواهد شد.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('انصراف')),
          ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('پایان جلسه')),
        ],
      ),
    );
  }

  Widget _netCard(BuildContext context, SessionController ctrl) {
    final t = T.of(context);
    final p = ctrl.hostPhase;
    Widget icon;
    Widget title;
    Widget? sub;

    switch (p) {
      case HostPhase.checking:
        icon = SmallSpinner(size: 16);
        title = Text('در حال بررسی شبکه…', style: _tt(t));
        sub = Text('وضعیت وای‌فای و هات‌اسپات', style: _st(t));
        break;
      case HostPhase.wifi:
        icon = _Dot(color: t.accent);
        title = Text('وای‌فای مشترک — سرور فعال است', style: _tt(t));
        sub = Text('گیرنده‌ها با کد وصل می‌شوند — آدرس نمایش داده نمی‌شود', style: _st(t));
        break;
      case HostPhase.waitingLocation:
        icon = _Dot(color: Colors.orange, pulse: true);
        title = Text('سرویس موقعیت مکانی خاموش است', style: _tt(t));
        sub = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'اندروید برای ساختن هات‌اسپات، روشن‌بودن «سرویس موقعیت مکانی» سیستم را می‌خواهد (حتی بدون ردیابی مکان شما). صفحهٔ تنظیمات باز شد — آن را روشن کنید؛ برنامه خودکار ادامه می‌دهد.',
              style: _st(t),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                TextButton(
                  onPressed: () => ctrl.reopenLocationSettings(),
                  child: const Text('باز کردن تنظیمات موقعیت'),
                ),
                TextButton(
                  onPressed: () => ctrl.allowHotspot(),
                  child: const Text('تلاش دوباره'),
                ),
              ],
            ),
          ],
        );
        break;
      case HostPhase.waitingWifi:
        icon = _Dot(color: Colors.orange, pulse: true);
        title = Text('وای‌فای خاموش است', style: _tt(t));
        sub = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'برای ساختن هات‌اسپات، وای‌فای باید روشن باشد. پنل وای‌فای باز شده است — آن را روشن کنید؛ برنامه خودکار ادامه می‌دهد.',
              style: _st(t),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                TextButton(
                  onPressed: () => ctrl.reopenWifiPanel(),
                  child: const Text('باز کردن پنل وای‌فای'),
                ),
                TextButton(
                  onPressed: () => ctrl.allowHotspot(),
                  child: const Text('تلاش دوباره'),
                ),
              ],
            ),
          ],
        );
        break;
      case HostPhase.waitingHotspot:
        icon = _Dot(color: Colors.orange, pulse: true);
        title = Text('وای‌فای متصل نیست', style: _tt(t));
        sub = Row(children: [SmallSpinner(size: 12), const SizedBox(width: 8), Text('آماده‌سازی تبدیل به هات‌اسپات…', style: _st(t))]);
        break;
      case HostPhase.enablingHotspot:
        icon = _Dot(color: Colors.orange, pulse: true);
        title = Text('فعال‌سازی هات‌اسپات…', style: _tt(t));
        sub = Text('تنظیمات وای‌فای باز شد — هات‌اسپات را روشن کنید و به برنامه برگردید', style: _st(t));
        break;
      case HostPhase.hotspot:
        icon = _Dot(color: t.accent);
        title = Text('هات‌اسپات فعال — سرور روی آن اجراست', style: _tt(t));
        sub = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'هات‌اسپات دائمی نیست: اگر ۵ دقیقه هیچ گیرنده‌ای وصل نشود، جلسه خودکار بسته می‌شود. پس از پایان جلسه، هات‌اسپات را خاموش کنید.',
              style: _st(t),
            ),
          ],
        );
        break;
      case HostPhase.noNetwork:
      case HostPhase.denied:
        icon = _Dot(color: t.danger);
        title = Text(
          p == HostPhase.denied ? 'میزبانی متوقف شد' : 'هیچ شبکه‌ای پیدا نشد',
          style: _tt(t),
        );
        sub = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              p == HostPhase.denied
                  ? 'برای میزبانی، وای‌فای یا هات‌اسپات لازم است'
                  : 'این دستگاه را به وای‌فای یا کابل شبکه وصل کنید',
              style: _st(t),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () {
                _askedHotspot = false;
                ctrl.startHosting();
              },
              child: const Text('تلاش دوباره'),
            ),
          ],
        );
        break;
      case HostPhase.closed:
        icon = _Dot(color: t.text2);
        title = Text('جلسه بسته شد', style: _tt(t));
        break;
      default:
        icon = _Dot(color: t.text2);
        title = Text('—', style: _tt(t));
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: icon),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                if (sub != null) ...[
                  const SizedBox(height: 4),
                  sub,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  TextStyle _tt(T t) => TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text);
  TextStyle _st(T t) => TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, height: 1.8, color: t.text2);

  Widget _qrCard(BuildContext context, SessionController ctrl) {
    final t = T.of(context);
    final data = ctrl.qrData;
    final hot = ctrl.hostPhase == HostPhase.hotspot;
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: data.isEmpty
                ? const SizedBox(width: 190, height: 190)
                : QrImageView(
                    data: data,
                    version: QrVersions.auto,
                    size: 190,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF2E1503)),
                    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF2E1503)),
                  ),
          ),
          const SizedBox(height: 12),
          Text(
            hot
                ? (ctrl.apMechanism == 'wifidirect'
                    ? 'اتصال Wi‑Fi Direct (بدون هات‌اسپات سیستمی) — رمز داخل کد است و گیرنده بدون تایپ وصل می‌شود'
                    : 'رمز هات‌اسپات داخل همین کد است؛ گیرنده بدون تایپ وصل می‌شود — کد پس از هر جلسه عوض می‌شود')
                : 'گیرنده‌ها با «پیوستن» این کد را اسکن می‌کنند؛ رمز جلسه داخل کد است و نمایش داده نمی‌شود',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, height: 1.8, color: t.text2),
          ),
          const SizedBox(height: 8),
          if (ctrl.nfcReady) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.nfc_rounded, size: 14, color: t.accent),
                const SizedBox(width: 6),
                Text(
                  'NFC فعال — گوشی گیرنده را به این گوشی نزدیک کنید',
                  style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, fontWeight: FontWeight.w700, color: t.accent),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          Text(
            'آدرس، پورت و رمز جلسه فقط داخل کد/برچسب رمزنگاری‌شده جابه‌جا می‌شود — روی صفحه نمایش داده نمی‌شود',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 10.5, height: 1.7, color: t.text2.withValues(alpha: .8)),
          ),
        ],
      ),
    );
  }

  Widget _hotspotInputs(BuildContext context, SessionController ctrl) {
    final t = T.of(context);
    // auto mechanism (in-app hotspot / Wi-Fi Direct): credentials are set by
    // the system and already inside the QR — never show them to the user
    if (ctrl.hotspotAuto && ctrl.hotspotSsidInput.trim().isNotEmpty) {
      return SoftCard(
        child: Row(
          children: [
            Icon(Icons.lock_outline_rounded, size: 16, color: t.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'نام و رمز اتصال خودکار تنظیم شد',
                    style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w800, color: t.text),
                  ),
                  Text(
                    'داخل کد QR است و نمایش داده نمی‌شود — پس از پایان جلسه باطل می‌شود',
                    style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, height: 1.8, color: t.text2),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'مشخصات هات‌اسپات سیستمی (حالت دستی)',
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w800, color: t.text),
          ),
          const SizedBox(height: 4),
          Text(
            'اگر «پیوند» نتوانست هات‌اسپات خودکار بسازد، هات‌اسپات را از تنظیمات گوشی روشن کنید و نام و رمزش را همین‌جا وارد کنید — داخل کد QR قرار می‌گیرد و گیرنده بدون پرسیدن وصل می‌شود.',
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, height: 1.8, color: t.text2),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _ssidCtl,
            onChanged: (v) => ctrl.setHotspotInfo(v, _passCtl.text),
            decoration: const InputDecoration(hintText: 'نام هات‌اسپات (مثلاً Peyvand_A3F7)'),
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, color: t.text),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _passCtl,
            onChanged: (v) => ctrl.setHotspotInfo(_ssidCtl.text, v),
            decoration: const InputDecoration(hintText: 'رمز هات‌اسپات'),
            obscureText: true,
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, color: t.text),
          ),
        ],
      ),
    );
  }

  Widget _devicesCard(BuildContext context, SessionController ctrl) {
    final t = T.of(context);
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('دستگاه‌های متصل', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  fa(ctrl.peers.length),
                  style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, fontWeight: FontWeight.w800, color: t.accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (ctrl.peers.isEmpty)
            const EmptyHint('منتظر گیرنده‌ها… کد را نشان دهید تا وصل شوند', icon: Icons.devices_rounded)
          else
            ...ctrl.peers.asMap().entries.map((e) {
              final p = e.value;
              return DeviceTile(
                index: e.key,
                name: p.name,
                subtitle: 'آمادهٔ دریافت',
                trailing: TextButton(
                  onPressed: () => ctrl.sendSharedToPeer(p),
                  child: const Text('ارسال'),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _sharedCard(BuildContext context, SessionController ctrl) {
    final t = T.of(context);
    final shared = ctrl.server!.shared;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('فایل‌های آمادهٔ ارسال', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text)),
          const SizedBox(height: 10),
          ...shared.map((s) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    FileTypeIcon(name: s.name, size: 30),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w600, color: t.text),
                      ),
                    ),
                    Text(
                      fmtSize(s.size),
                      style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }

  Widget _receivedCard(BuildContext context, SessionController ctrl) {
    final t = T.of(context);
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('دریافتی‌ها', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text)),
              const Spacer(),
              TextButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReceivedScreen())),
                icon: const Icon(Icons.folder_open_rounded, size: 14),
                label: const Text('همهٔ دریافتی‌ها'),
              ),
            ],
          ),
          Text(
            'ذخیره در ${ctrl.receiveDirPath.isEmpty ? 'Download/Peyvand' : ctrl.receiveDirPath}',
            style: TextStyle(fontFamily: 'monospace', fontSize: 10.5, color: t.accent),
          ),
          const SizedBox(height: 10),
          ...ctrl.received.reversed.map((f) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    FileTypeIcon(name: f.name, size: 30),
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
                            '${f.fromName} · ${fmtSize(f.size)}',
                            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'کپی مسیر',
                      onPressed: () => ctrl.copyReceivedPath(f),
                      icon: const Icon(Icons.copy_rounded, size: 15),
                    ),
                    TextButton(
                      onPressed: () => ctrl.shareBackReceived(f),
                      child: const Text('پخش مجدد'),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }
}

/// small static dot for net card rows
class _Dot extends StatelessWidget {
  const _Dot({required this.color, this.pulse = false});
  final Color color;
  final bool pulse;

  @override
  Widget build(BuildContext context) {
    if (!pulse) {
      return Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
    }
    return _PulsingDot(color: color);
  }
}

class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.color});
  final Color color;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: .35, end: 1).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
      child: Container(width: 10, height: 10, decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle)),
    );
  }
}