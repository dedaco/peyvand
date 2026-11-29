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
  bool _camRequested = false;

  @override
  void initState() {
    super.initState();
    _requestCamera();
  }

  Future<void> _requestCamera() async {
    if (_camRequested || !SessionController.I.isAndroid) return;
    _camRequested = true;
    try {
      await [Permission.camera].request();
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
                    pulse: scanning || ctrl.joinPhase == JoinPhase.connecting,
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
          body: 'برای انتقال، هر دو گوشی باید روی یک شبکه باشند. اگر میزبان روی هات‌اسپات است، پس از اسکن کد، نام و رمز هات‌اسپات خودکار خوانده می‌شود. اول وای‌فای یا هات‌اسپات میزبان را وصل کنید:',
          actions: [
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      try {
                        const AndroidIntent(action: 'android.settings.WIFI_SETTINGS').launch();
                      } catch (_) {}
                    },
                    child: const Text('باز کردن تنظیمات وای‌فای'),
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

  Widget _scanner(BuildContext context, SessionController ctrl, T t) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  fit: BoxFit.cover,
                  onDetect: (BarcodeCapture capture) {
                    for (final b in capture.barcodes) {
                      final code = b.rawValue;
                      if (code != null && code.isNotEmpty) {
                        ctrl.onQrScanned(code);
                        break;
                      }
                    }
                  },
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
        ),
        const SizedBox(height: 14),
        Text(
          'اطلاعات اتصال (آدرس، شبکه و رمز جلسه) خودکار از داخل کد خوانده می‌شود — نیازی به تایپ نیست.',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, height: 1.8, color: t.text2),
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

  Widget _connecting(SessionController ctrl, T t) {
    final p = ctrl.pendingPayload;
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
          if (p != null) ...[
            const SizedBox(height: 4),
            Text('${p.ip} : ${p.port}', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12, color: t.text2)),
          ],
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
