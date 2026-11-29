import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../services/session_controller.dart';
import '../widgets/common.dart';

/// Windows desktop shell: sidebar + four panels, mirroring the mockup.
class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key});

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  int _panel = 0;
  List<DiscoveryHit> _hits = <DiscoveryHit>[];
  bool _scanning = false;
  bool _scannedOnce = false;

  static const _titles = <String>['میزبانی — سرور اتصال موبایل‌ها', 'کامپیوترهای شبکهٔ محلی', 'انتقال فایل', 'تنظیمات'];

  Future<void> _scan() async {
    final ctrl = SessionController.I;
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final hits = await ctrl.scanLan();
      if (!mounted) return;
      setState(() {
        _hits = hits;
        _scannedOnce = true;
        _scanning = false;
      });
      if (hits.isEmpty) {
        ctrl.snack('کامپیوتری پیدا نشد — مطمئن شوید روی سیستم دیگر «پیوند» در حال میزبانی است و فایروال اجازه داده', level: MsgLevel.warn);
      } else {
        ctrl.snack('${fa(hits.length)} کامپیوتر پیدا شد', level: MsgLevel.success);
      }
    } catch (_) {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = SessionController.I;
    final t = T.of(context);
    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        return Scaffold(
          body: Row(
            children: [
              _sidebar(context, ctrl, t),
              const VerticalDivider(width: 1, color: Color(0x00000000)),
              Expanded(
                child: Container(
                  color: t.bg,
                  child: Column(
                    children: [
                      _header(context, ctrl, t),
                      Divider(height: 1, color: t.line),
                      Expanded(child: _panelBody(context, ctrl, t)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sidebar(BuildContext context, SessionController ctrl, T t) {
    Widget item(int i, IconData icon, String label) {
      final on = _panel == i;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Material(
          color: on ? t.accent.withValues(alpha: .16) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              setState(() => _panel = i);
              if (i == 1 && !_scannedOnce && !_scanning) _scan();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  Icon(icon, size: 17, color: on ? t.accent : t.text2),
                  const SizedBox(width: 10),
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: 'Vazirmatn',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: on ? t.accent : t.text,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 218,
      color: t.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(11)),
                  child: Icon(Icons.swap_horiz_rounded, color: t.accentInk, size: 18),
                ),
                const SizedBox(width: 10),
                Text(
                  'پیوند',
                  style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 16, fontWeight: FontWeight.w800, color: t.text),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          item(0, Icons.wifi_tethering_rounded, 'میزبانی (سرور)'),
          item(1, Icons.search_rounded, 'کامپیوترهای شبکه'),
          item(2, Icons.swap_vert_rounded, 'انتقال فایل'),
          item(3, Icons.tune_rounded, 'تنظیمات'),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Divider(height: 1, color: t.line),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _Dot(color: ctrl.hostPhase == HostPhase.wifi || ctrl.hostPhase == HostPhase.hotspot ? t.accent : t.text2),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        ctrl.hostPhase == HostPhase.wifi || ctrl.hostPhase == HostPhase.hotspot ? 'سرور فعال' : 'سرور خاموش',
                        style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, color: t.text2),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, SessionController ctrl, T t) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 14),
      child: Row(
        children: [
          Text(
            _titles[_panel],
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 17, fontWeight: FontWeight.w800, color: t.text),
          ),
          const Spacer(),
          if (_panel == 0)
            ElevatedButton.icon(
              onPressed: ctrl.hostPhase == HostPhase.wifi || ctrl.hostPhase == HostPhase.hotspot
                  ? null
                  : () => ctrl.startHosting(),
              icon: Icon(
                ctrl.hostPhase == HostPhase.wifi || ctrl.hostPhase == HostPhase.hotspot
                    ? Icons.check_circle_outline_rounded
                    : Icons.play_circle_outline_rounded,
                size: 16,
              ),
              label: Text(
                ctrl.hostPhase == HostPhase.wifi || ctrl.hostPhase == HostPhase.hotspot ? 'سرور فعال است' : 'شروع سرور',
              ),
            ),
          if (_panel == 0 && (ctrl.hostPhase == HostPhase.wifi || ctrl.hostPhase == HostPhase.hotspot))
            const SizedBox(width: 8),
          if (_panel == 0 && (ctrl.hostPhase == HostPhase.wifi || ctrl.hostPhase == HostPhase.hotspot))
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: t.danger, side: BorderSide(color: t.danger.withValues(alpha: .4))),
              onPressed: () => ctrl.endHosting(),
              icon: const Icon(Icons.stop_circle_outlined, size: 15),
              label: const Text('پایان'),
            ),
        ],
      ),
    );
  }

  Widget _panelBody(BuildContext context, SessionController ctrl, T t) {
    switch (_panel) {
      case 0:
        return _hostPanel(context, ctrl, t);
      case 1:
        return _lanPanel(context, ctrl, t);
      case 2:
        return _transPanel(context, ctrl, t);
      default:
        return _settingsPanel(context, ctrl, t);
    }
  }

  // ───────────────────────── host panel ─────────────────────────

  Widget _hostPanel(BuildContext context, SessionController ctrl, T t) {
    final live = ctrl.hostPhase == HostPhase.wifi || ctrl.hostPhase == HostPhase.hotspot;
    final data = ctrl.qrData;

    if (ctrl.hostPhase == HostPhase.checking) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text('در حال بررسی شبکه…', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, color: t.text)),
          ],
        ),
      );
    }

    if (ctrl.hostPhase == HostPhase.noNetwork || ctrl.hostPhase == HostPhase.denied) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off_rounded, size: 40, color: t.danger),
            const SizedBox(height: 12),
            Text(
              'هیچ شبکه‌ای پیدا نشد',
              style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 15, fontWeight: FontWeight.w800, color: t.text),
            ),
            const SizedBox(height: 6),
            Text(
              'این کامپیوتر را به وای‌فای یا کابل شبکه وصل کنید',
              style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12, color: t.text2),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 22),
      children: [
        Text(
          'در انتقال «موبایل ↔ ویندوز» سرور همیشه این کامپیوتر است و گوشی فقط با اسکن کد وصل می‌شود.',
          style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, height: 1.8, color: t.text2),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // QR side
            SoftCard(
              padding: const EdgeInsets.all(18),
              child: SizedBox(
                width: 240,
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                      child: live && data.isNotEmpty
                          ? QrImageView(
                              data: data,
                              version: QrVersions.auto,
                              size: 200,
                              backgroundColor: Colors.white,
                              eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF2E1503)),
                              dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF2E1503)),
                            )
                          : SizedBox(width: 200, height: 200, child: Center(child: Text('سرور خاموش است', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12, color: t.text2)))),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'موبایل با «پیوستن» این کد را اسکن می‌کند؛ آدرس و رمز جلسه داخل کد است',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 10.5, height: 1.8, color: t.text2),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SoftCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _Dot(color: live ? t.accent : t.text2, pulse: live),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                live ? 'سرور فعال — ${ctrl.advertiseIp} : ${ctrl.serverPort}' : 'سرور خاموش — از دکمهٔ «شروع سرور» استفاده کنید',
                                style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, fontWeight: FontWeight.w800, color: t.text),
                              ),
                            ),
                          ],
                        ),
                        if (live) ...[
                          PassRow(
                            label: 'رمز جلسهٔ جاری (یک‌بارمصرف)',
                            value: ctrl.server?.token ?? '',
                            note: 'رمز با هر اجرای سرویس عوض می‌شود و فقط داخل کد QR منتشر می‌شود؛ بدون آن هیچ دسترسی به فایل‌ها ممکن نیست.',
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SoftCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('گوشی‌های متصل', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text)),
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
                          const EmptyHint('منتظر گیرنده‌ها… کد را با گوشی اسکن کنید', icon: Icons.smartphone_rounded)
                        else
                          ...ctrl.peers.asMap().entries.map((e) => DeviceTile(
                                index: e.key,
                                name: e.value.name,
                                subtitle: '${e.value.ip} · آمادهٔ دریافت',
                                trailing: TextButton(
                                  onPressed: () => ctrl.sendSharedToPeer(e.value),
                                  child: const Text('ارسال'),
                                ),
                              )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: ctrl.peers.isNotEmpty ? () => ctrl.hostSendFlow() : null,
                    icon: const Icon(Icons.send_rounded, size: 16),
                    label: Text(ctrl.peers.isNotEmpty ? 'ارسال فایل به ${fa(ctrl.peers.length)} گیرنده' : 'ارسال فایل به گیرنده‌ها'),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (ctrl.received.isNotEmpty) ...[
          const SizedBox(height: 14),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('دریافتی‌ها', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text)),
                const SizedBox(height: 10),
                ...ctrl.received.map((f) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        children: [
                          Icon(Icons.download_done_rounded, size: 16, color: t.accent),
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
                                  'از ${f.fromName} · ${fmtSize(f.size)}',
                                  style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2),
                                ),
                              ],
                            ),
                          ),
                          TextButton(onPressed: () => ctrl.shareBackReceived(f), child: const Text('پخش مجدد')),
                        ],
                      ),
                    )),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ───────────────────────── lan panel ─────────────────────────

  Widget _lanPanel(BuildContext context, SessionController ctrl, T t) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 22),
      children: [
        Text(
          'ویندوز به ویندوز: سیستم‌های دارای «پیوند» روی همین شبکه با جستجوی UDP پیدا می‌شوند — نام و IP آن‌ها در لیست می‌آید.',
          style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, height: 1.8, color: t.text2),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            ElevatedButton.icon(
              onPressed: _scanning ? null : _scan,
              icon: _scanning
                  ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: t.accentInk))
                  : const Icon(Icons.search_rounded, size: 16),
              label: Text(_scanning ? 'در حال جستجو…' : 'جستجو در شبکه'),
            ),
            const SizedBox(width: 10),
            if (_scannedOnce && !_scanning)
              OutlinedButton(onPressed: _scan, child: const Text('جستجوی مجدد')),
          ],
        ),
        const SizedBox(height: 14),
        if (_hits.isEmpty)
          EmptyHint(
            _scannedOnce
                ? 'کامپیوتری پیدا نشد — روی سیستم دیگر «پیوند» را باز کنید و سرور را شروع کنید'
                : 'برای دیدن کامپیوترها، جستجو را اجرا کنید',
            icon: Icons.computer_rounded,
          )
        else
          ..._hits.map((h) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: t.line),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: t.accent.withValues(alpha: .14), shape: BoxShape.circle),
                      child: Icon(Icons.computer_rounded, size: 17, color: t.accent),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            h.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w700, color: t.text),
                          ),
                          Text(
                            '${h.ip} : ${h.port}',
                            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, color: t.text2),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        await ctrl.connectToDiscovery(h);
                        setState(() => _panel = 2);
                      },
                      child: const Text('اتصال'),
                    ),
                  ],
                ),
              )),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(Icons.shield_outlined, size: 14, color: t.text2),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'اگر لیست خالی می‌ماند، اجازهٔ «پیوند» را در Windows Firewall برای شبکه‌های خصوصی بدهید (پورت‌های 2121 و 2122).',
                style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 10.5, height: 1.8, color: t.text2),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ───────────────────────── transfer panel ─────────────────────────

  Widget _transPanel(BuildContext context, SessionController ctrl, T t) {
    final hasSession = ctrl.server != null || (ctrl.client?.connected ?? false);
    if (!hasSession) {
      return Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 460),
          padding: const EdgeInsets.all(26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.link_off_rounded, size: 36, color: t.text2),
              const SizedBox(height: 12),
              Text(
                'اتصالی برقرار نیست',
                style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 15, fontWeight: FontWeight.w800, color: t.text),
              ),
              const SizedBox(height: 8),
              Text(
                'از «میزبانی» برای اتصال موبایل‌ها یا از «کامپیوترهای شبکه» برای ویندوز به ویندوز، یک طرف را انتخاب کنید.',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, height: 1.9, color: t.text2),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: () => setState(() => _panel = 0),
                    child: const Text('رفتن به میزبانی'),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: () {
                      setState(() => _panel = 1);
                      if (!_scannedOnce && !_scanning) _scan();
                    },
                    child: const Text('جستجوی کامپیوترها'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final isHost = ctrl.server != null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 22),
      children: [
        Row(
          children: [
            Icon(isHost ? Icons.wifi_tethering_rounded : Icons.link_rounded, size: 16, color: t.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isHost
                    ? (ctrl.peers.isEmpty
                        ? 'کد میزبانی فعال است — منتظر گیرنده‌ها…'
                        : 'متصل به: ${ctrl.peers.map((p) => p.name).join('، ')}')
                    : 'میزبان: ${ctrl.serverNameLabel}',
                style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w700, color: t.text),
              ),
            ),
            if (!isHost)
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: t.danger, side: BorderSide(color: t.danger.withValues(alpha: .4))),
                onPressed: () => ctrl.leaveClientSession(),
                child: const Text('پایان اتصال'),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text('ارسال', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, fontWeight: FontWeight.w800, color: t.text2)),
        const SizedBox(height: 8),
        Material(
          color: t.surface,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: () => ctrl.pickAndAddFiles(),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: t.accent.withValues(alpha: .4)),
              ),
              child: Column(
                children: [
                  Icon(Icons.drag_handle_rounded, size: 22, color: t.accent),
                  const SizedBox(height: 8),
                  Text(
                    'فایل‌ها را انتخاب کنید',
                    style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isHost ? 'پس از انتخاب، به همهٔ گیرنده‌ها ارسال می‌شود' : 'انتخاب چندتایی',
                    style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, color: t.text2),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        ...ctrl.tasks.map((task) => TaskTile(
              task: task,
              onCancel: (task.status == TaskStatus.active || task.status == TaskStatus.queued)
                  ? () => ctrl.cancelTask(task)
                  : null,
            )),
        if (!isHost && ctrl.remoteShared.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('فایل‌های میزبان — قابل دریافت', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, fontWeight: FontWeight.w800, color: t.text2)),
          const SizedBox(height: 8),
          ...ctrl.remoteShared.map((s) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: t.line),
                ),
                child: Row(
                  children: [
                    Icon(Icons.insert_drive_file_rounded, size: 16, color: t.blue),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w600, color: t.text),
                      ),
                    ),
                    Text(fmtSize(s.size), style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2)),
                    TextButton(onPressed: () => ctrl.fetchRemote(s), child: const Text('دریافت')),
                  ],
                ),
              )),
        ],
        const SizedBox(height: 8),
        Text('دریافتی‌ها', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, fontWeight: FontWeight.w800, color: t.text2)),
        const SizedBox(height: 8),
        if (ctrl.received.isEmpty)
          const EmptyHint('هنوز فایلی دریافت نشده است', icon: Icons.download_rounded)
        else
          ...ctrl.received.map((f) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(color: t.surface2, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    Icon(Icons.download_done_rounded, size: 16, color: t.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${f.name} — از ${f.fromName} · ${fmtSize(f.size)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12.5, fontWeight: FontWeight.w600, color: t.text),
                      ),
                    ),
                  ],
                ),
              )),
      ],
    );
  }

  // ───────────────────────── settings panel ─────────────────────────

  Widget _settingsPanel(BuildContext context, SessionController ctrl, T t) {
    Widget themeSeg(String label, ThemeMode mode) {
      final on = ctrl.themeMode == mode;
      return GestureDetector(
        onTap: () => ctrl.setThemeMode(mode),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 18),
          decoration: BoxDecoration(
            color: on ? t.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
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
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 22),
      children: [
        Container(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SoftCard(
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
                            Text('نام دستگاه', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text)),
                            Text('نامی که به دستگاه‌های دیگر نمایش داده می‌شود', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2)),
                          ],
                        ),
                      ),
                      Text(ctrl.deviceName, style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 12, color: t.text2)),
                      TextButton(
                        onPressed: () async {
                          final ctl = TextEditingController(text: ctrl.deviceName);
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('نام دستگاه'),
                              content: TextField(controller: ctl, maxLength: 30),
                              actions: [
                                TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('انصراف')),
                                ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('ذخیره')),
                              ],
                            ),
                          );
                          if (ok == true) ctrl.setDeviceName(ctl.text);
                        },
                        child: const Text('تغییر'),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: t.line),
                Padding(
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
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            themeSeg('سیستم', ThemeMode.system),
                            themeSeg('روشن', ThemeMode.light),
                            themeSeg('تاریک', ThemeMode.dark),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: t.line),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ذخیرهٔ دریافتی‌ها', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text)),
                            Text('در پوشهٔ Downloads/Peyvand', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2)),
                          ],
                        ),
                      ),
                      Switch(value: ctrl.autoSave, onChanged: (v) => ctrl.setAutoSave(v)),
                    ],
                  ),
                ),
                Divider(height: 1, color: t.line),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('پروتکل انتقال', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text)),
                            Text('رمزنگاری جلسه (ECDH + AES-GCM) روی پورت 2121 — امن و قفل‌شده', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2)),
                          ],
                        ),
                      ),
                      Icon(Icons.lock_outline_rounded, size: 15, color: t.text2),
                      const SizedBox(width: 6),
                      Text('قفل‌شده', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, fontWeight: FontWeight.w700, color: t.text2)),
                    ],
                  ),
                ),
                Divider(height: 1, color: t.line),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('فایروال', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, fontWeight: FontWeight.w800, color: t.text)),
                            Text('برای دیدن کامپیوترهای شبکه، اجازه در شبکه‌های خصوصی لازم است', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2)),
                          ],
                        ),
                      ),
                      Text('پورت 2121 و 2122', style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11.5, color: t.text2)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            'پیوند برای ویندوز · نسخهٔ ۰.۱.۰',
            style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 11, color: t.text2.withValues(alpha: .8)),
          ),
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, this.pulse = false});
  final Color color;
  final bool pulse;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
