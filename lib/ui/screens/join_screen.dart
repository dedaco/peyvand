import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../services/session_controller.dart';
import '../../ui/widgets/common.dart';
import 'transfer_screen.dart';

class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key});

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  bool _pushedTransfer = false;

  // camera permission is resolved BEFORE the scanner widget is built —
  // building MobileScanner while the permission dialog is still up is what
  // made the first scan show a black preview on some devices
  bool? _camGranted; // null = checking

  @override
  void initState() {
    super.initState();
    _prepareCamera();
  }

  Future<void> _prepareCamera() async {
    if (!SessionController.I.isAndroid) {
      if (mounted) setState(() => _camGranted = false); // Windows: manual path
      return;
    }
    try {
      var st = await Permission.camera.status;
      if (!st.isGranted && !st.isPermanentlyDenied) {
        st = await Permission.camera.request();
      }
      if (!mounted) return;
      setState(() => _camGranted = st.isGranted);
    } catch (_) {
      if (mounted) setState(() => _camGranted = false);
    }
  }

  Future<void> _grantCamera() async {
    try {
      var st = await Permission.camera.status;
      if (st.isPermanentlyDenied) {
        await openAppSettings();
        return;
      }
      st = await Permission.camera.request();
      if (!mounted) return;
      setState(() => _camGranted = st.isGranted);
    } catch (_) {}
  }

  void _maybePushTransfer(SessionController ctrl) {
    if (ctrl.joinPhase == JoinPhase.connected && !_pushedTransfer) {
      _pushedTransfer = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TransferScreen()));
        // returned from transfer screen → leave the session
        await ctrl.leaveClientSession();
        ctrl.resetJoin();
        if (mounted) setState(() => _pushedTransfer = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = SessionController.I;
    final t = T.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('پیوستن'),
        actions: [
          AnimatedBuilder(
            animation: ctrl,
            builder: (context, _) {
              final scanning = ctrl.joinPhase == JoinPhase.scanning;
              return Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Center(
                  child: PillChip(
                    label: _phaseLabel(ctrl.joinPhase),
                    color: ctrl.joinPhase == JoinPhase.failed ? t.danger : t.accent,
                    pulse: scanning || ctrl.joinPhase == JoinPhase.connecting || ctrl.joinPhase == JoinPhase.waitingNetwork,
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
            _maybePushTransfer(ctrl);
            switch (ctrl.joinPhase) {
              case JoinPhase.idle:
              case JoinPhase.checking:
                return _checking(t);
              case JoinPhase.offline:
                return _offlineGate(context, ctrl, t);
              case JoinPhase.wifiOff:
                return _wifiGate(context, ctrl, t);
              case JoinPhase.waitingNetwork:
                return _networkGate(context, ctrl, t);
              case JoinPhase.scanning:
                return _scanner(context, ctrl, t);
              case JoinPhase.connecting:
                return _connecting(ctrl, t);
              case JoinPhase.failed:
                return _failedGate(context, ctrl, t);
              case JoinPhase.connected:
                return _checking(t);
            }
          },
        ),
      ),
    );
  }

  String _phaseLabel(JoinPhase p) {
    switch (p) {
      case JoinPhase.checking:
        return 'بررسی';
      case JoinPhase.offline:
        return 'آفلاین';
      case JoinPhase.wifiOff:
        return 'وای‌فای';
      case JoinPhase.waitingNetwork:
        return 'شبکه';
      case JoinPhase.scanning:
        return 'اسکن';
      case JoinPhase.connecting:
        return 'اتصال';
      case JoinPhase.connected:
        return 'متصل';
      case JoinPhase.failed:
        return 'ناموفق';
      default:
        return '—';
    }
  }

  Widget _checking(T t) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 14),
          Text(
            'در حال بررسی شبکه…',
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w700, color: t.text),
          ),
          const SizedBox(height: 4),
          Text('وضعیت وای‌فای و هات‌اسپات', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, color: t.text2)),
        ],
      ),
    );
  }

  Widget _offlineGate(BuildContext context, SessionController ctrl, T t) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const SizedBox(height: 10),
        _GateCard(
          t: t,
          icon: Icons.wifi_off_rounded,
          iconColor: t.danger,
          title: 'به هیچ شبکهٔ وای‌فای متصل نیستید',
          body: 'برای انتقال، هر دو گوشی باید روی یک شبکه باشند. اگر میزبان روی هات‌اسپات است، پس از اسکن کد، نام و رمز هات‌اسپات خودکار خوانده و وصل می‌شوید. اول وای‌فای را روشن کنید:',
          actions: [
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => ctrl.openWifiPanel(),
                    child: const Text('روشن کردن وای‌فای'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => ctrl.startJoining(),
                    child: const Text('وصل شدم؛ بررسی کن'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  /// Wi-Fi was off when the QR was scanned — the system panel is open and
  /// the app continues automatically once Wi-Fi is back on.
  Widget _wifiGate(BuildContext context, SessionController ctrl, T t) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const SizedBox(height: 10),
        _GateCard(
          t: t,
          icon: Icons.wifi_off_rounded,
          iconColor: Colors.orange,
          title: 'وای‌فای خاموش است',
          body: 'برای وصل‌شدن به هات‌اسپات میزبان، وای‌فای باید روشن باشد. پنل وای‌فای باز شده است — آن را روشن کنید؛ برنامه خودکار ادامه می‌دهد.',
          actions: [
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => ctrl.reopenWifiPanel(),
                    child: const Text('باز کردن پنل وای‌فای'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => ctrl.resetJoin(),
                    child: const Text('لغو'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  /// Auto-joining the host's hotspot network (Wi-Fi suggestion sent, waiting
  /// for the interface with live AP-search feedback and manual fallback).
  Widget _networkGate(BuildContext context, SessionController ctrl, T t) {
    final p = ctrl.pendingPayload;
    final ssid = p?.ssid ?? '';
    final found = ctrl.joinApFound;
    final body = found
        ? 'شبکهٔ «$ssid» در محدوده پیدا شد (سیگنال: ${_signalLabel(ctrl.joinApLevel)}) — در حال وصل‌شدن… با وصل‌شدن به هات‌اسپات میزبان، اینترنت موبایل قطع می‌شود (انتقال بدون اینترنت است).'
        : 'در جست‌وجوی شبکهٔ «$ssid»… درخواست اتصال به آن ثبت شده است. اگر شبکه پیدا نمی‌شود، مطمئن شوید گوشی میزبان در حالت «میزبانی» است و نزدیک شماست. با وصل‌شدن به هات‌اسپات، اینترنت موبایل قطع می‌شود.';
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const SizedBox(height: 10),
        _GateCard(
          t: t,
          icon: found ? Icons.network_wifi_rounded : Icons.wifi_find_rounded,
          iconColor: found ? Colors.green : t.accent,
          title: found ? 'شبکهٔ میزبان پیدا شد' : 'در حال وصل‌شدن به «$ssid»',
          body: body,
          actions: [
            Center(child: SmallSpinner(size: 20)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      try {
                        const AndroidIntent(action: 'android.settings.WIFI_SETTINGS').launch();
                      } catch (_) {}
                    },
                    child: const Text('وصل شدن دستی'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => ctrl.resetJoin(),
                    child: const Text('لغو'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  String _signalLabel(int level) {
    if (level == 0) return 'نامشخص';
    if (level >= -55) return 'قوی';
    if (level >= -67) return 'متوسط';
    return 'ضعیف';
  }

  Widget _scanner(BuildContext context, SessionController ctrl, T t) {
    // Desktop/other platforms: no camera scanner — manual entry only
    if (!ctrl.isAndroid) return _manualOnlyCard(context, ctrl, t);
    // camera permission not resolved yet / denied → gate, never a black box
    final granted = _camGranted;
    if (granted == null) {
      return Center(child: SmallSpinner(size: 22));
    }
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        if (granted)
          _ScannerCard(
            onCode: (code) => ctrl.onQrScanned(code),
          )
        else
          _GateCard(
            t: t,
            icon: Icons.photo_camera_rounded,
            iconColor: t.danger,
            title: 'دسترسی دوربین داده نشده',
            body: 'برای اسکن کد QR میزبان، به دوربین نیاز داریم.',
            actions: [
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _grantCamera,
                      child: const Text('اجازه دسترسی به دوربین'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        const SizedBox(height: 14),
        Text(
          'اطلاعات اتصال خودکار از داخل کد خوانده می‌شود — آدرس، شبکه و رمز جلسه نمایش داده نمی‌شوند و نیازی به تایپ نیست.',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, height: 1.8, color: t.text2),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.nfc_rounded, size: 14, color: t.text2),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'اگر گوشی میزبان NFC دارد، کافی است گوشی‌ها را پشت‌به‌پشت به هم نزدیک کنید — بدون اسکن',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, height: 1.7, color: t.text2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Center(
          child: TextButton(
            onPressed: () => _manualDialog(context, ctrl),
            child: const Text('ورود دستی (پیشرفته)'),
          ),
        ),
        Center(
          child: TextButton(
            onPressed: () => ctrl.startJoining(),
            child: const Text('بررسی مجدد شبکه'),
          ),
        ),
      ],
    );
  }

  Widget _manualOnlyCard(BuildContext context, SessionController ctrl, T t) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        _GateCard(
          t: t,
          icon: Icons.keyboard_rounded,
          iconColor: t.accent,
          title: 'ورود دستی',
          body: 'روی ویندوز اسکن QR در دسترس نیست — آدرس، پورت و رمز جلسه را از میزبان بگیرید و وارد کنید.',
          actions: [
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _manualDialog(context, ctrl),
                    child: const Text('ورود دستی'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _connecting(SessionController ctrl, T t) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 14),
          Text(
            'در حال اتصال به میزبان…',
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w700, color: t.text),
          ),
        ],
      ),
    );
  }

  Widget _failedGate(BuildContext context, SessionController ctrl, T t) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const SizedBox(height: 10),
        _GateCard(
          t: t,
          icon: Icons.error_outline_rounded,
          iconColor: t.danger,
          title: 'اتصال انجام نشد',
          body: ctrl.joinError ?? 'دوباره تلاش کنید.',
          actions: [
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      ctrl.resetJoin();
                      ctrl.startJoining();
                    },
                    child: const Text('اسکن دوباره'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => ctrl.resetJoin(),
                    child: const Text('بازگشت'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _manualDialog(BuildContext context, SessionController ctrl) async {
    final t = T.of(context);
    final ipCtl = TextEditingController();
    final portCtl = TextEditingController(text: '2121');
    final tokenCtl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ورود دستی'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ipCtl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: 'IP میزبان (مثلاً 192.168.4.24)'),
              style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, color: t.text),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: portCtl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: 'پورت'),
              style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, color: t.text),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: tokenCtl,
              decoration: const InputDecoration(hintText: 'رمز جلسه'),
              style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, color: t.text),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('انصراف')),
          ElevatedButton(
            onPressed: () {
              final ip = ipCtl.text.trim();
              final port = int.tryParse(portCtl.text.trim()) ?? 2121;
              final token = tokenCtl.text.trim();
              Navigator.of(ctx).pop();
              if (ip.isNotEmpty && token.isNotEmpty) {
                ctrl.connectManual(ip, port, token);
              } else {
                ctrl.snack('آدرس و رمز جلسه را کامل وارد کنید', level: MsgLevel.error);
              }
            },
            child: const Text('اتصال'),
          ),
        ],
      ),
    );
  }
}

/// The QR preview with a fully managed controller: created only after the
/// permission gate, started explicitly, restarted on app resume, and a
/// friendly retry card instead of a black box when the camera fails.
class _ScannerCard extends StatefulWidget {
  const _ScannerCard({required this.onCode});
  final ValueChanged<String> onCode;

  @override
  State<_ScannerCard> createState() => _ScannerCardState();
}

class _ScannerCardState extends State<_ScannerCard> with WidgetsBindingObserver {
  MobileScannerController? _controller;
  bool _starting = false;
  Object? _error;
  int _gen = 0; // bumps on retry so the widget gets a fresh key

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // camera must be released when the app is not visible, and restarted
    // when it comes back — otherwise the preview stays black
    if (state == AppLifecycleState.resumed) {
      _start();
    } else if (state == AppLifecycleState.inactive || state == AppLifecycleState.hidden) {
      _controller?.stop();
    }
  }

  Future<void> _start() async {
    if (_starting || !mounted) return;
    _starting = true;
    try {
      _controller ??= MobileScannerController();
      await _controller!.start();
      if (mounted) setState(() => _error = null);
    } catch (e) {
      // one quiet retry after a short delay (camera warm-up races)
      await Future<void>.delayed(const Duration(milliseconds: 600));
      try {
        await _controller?.start();
        if (mounted) setState(() => _error = null);
      } catch (_) {
        if (mounted) setState(() => _error = e);
      }
    }
    _starting = false;
  }

  Future<void> _rebuild() async {
    setState(() => _gen++);
    await _controller?.dispose();
    _controller = null;
    _error = null;
    _start();
  }

  Widget _fallback(BuildContext context, Object? error) {
    return Container(
      color: Colors.black,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.photo_camera_rounded, color: Colors.white.withValues(alpha: .8), size: 28),
          const SizedBox(height: 10),
          Text(
            'دوربین آماده نشد',
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white.withValues(alpha: .9)),
          ),
          const SizedBox(height: 4),
          Text(
            'دوباره تلاش کنید؛ اگر باز هم سیاه ماند، اپ را ببندید و باز کنید',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: Colors.white.withValues(alpha: .7)),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: BorderSide(color: Colors.white.withValues(alpha: .5))),
            onPressed: _rebuild,
            child: const Text('تلاش دوباره'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    _controller = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final controller = _controller;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (controller == null || _error != null)
              _fallback(context, _error)
            else
              KeyedSubtree(
                key: ValueKey('scan-$_gen'),
                child: MobileScanner(
                  controller: controller,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, child) => _fallback(context, error),
                  onDetect: (BarcodeCapture capture) {
                    for (final b in capture.barcodes) {
                      final code = b.rawValue;
                      if (code != null && code.isNotEmpty) {
                        widget.onCode(code);
                        break;
                      }
                    }
                  },
                ),
              ),
            // corner frame
            IgnorePointer(
              child: Center(
                child: Container(
                  width: 210,
                  height: 210,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: t.accent, width: 2.5),
                  ),
                ),
              ),
            ),
            IgnorePointer(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  margin: const EdgeInsets.all(14),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: .55),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'دوربین را مقابلِ کدِ روی گوشی میزبان بگیرید',
                    style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, color: Colors.white.withValues(alpha: .92)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GateCard extends StatelessWidget {
  const _GateCard({required this.t, required this.icon, required this.iconColor, required this.title, required this.body, required this.actions});
  final T t;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: t.line),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: iconColor.withValues(alpha: .13), shape: BoxShape.circle),
            child: Icon(icon, color: iconColor, size: 26),
          ),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 15, fontWeight: FontWeight.w800, color: t.text)),
          const SizedBox(height: 8),
          Text(body, textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12, height: 1.9, color: t.text2)),
          const SizedBox(height: 16),
          ...actions,
        ],
      ),
    );
  }
}
