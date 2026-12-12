import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'committee_models.dart';
import 'providers.dart';

/// Opens the camera and returns the first QR text, or null if the user backed out.
typedef QrScanner = Future<String?> Function(BuildContext context);

Future<String?> scanQrWithCamera(BuildContext context) =>
    Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const _ScanPage()));

class JoinScreen extends ConsumerStatefulWidget {
  const JoinScreen({super.key, this.scanner = scanQrWithCamera});

  /// Injectable for tests.
  final QrScanner scanner;

  @override
  ConsumerState<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends ConsumerState<JoinScreen> {
  final _code = TextEditingController();
  JoinPreview? _preview;
  String? _previewCode; // the normalized code the preview belongs to

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _lookup(String raw) async {
    final code = normalizeJoinCode(raw);
    if (code.isEmpty) return;
    final p = await ref.read(committeeRepositoryProvider).previewJoinCode(code);
    if (!mounted) return;
    setState(() {
      _preview = p;
      _previewCode = code;
    });
  }

  Future<void> _lookupQuietly(String raw) async {
    try {
      await _lookup(raw);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _scan() async {
    final value = await widget.scanner(context);
    if (value == null || !mounted) return;
    final code = normalizeJoinCode(value);
    _code.text = code;
    await _lookupQuietly(code);
  }

  Future<void> _send() async {
    await ref.read(committeeRepositoryProvider).requestJoin(_previewCode!);
    ref.invalidate(myCommitteesProvider);
    if (!mounted) return;
    showOk(context, 'join.sent'.tr());
    context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final bangla = EasyLocalization.of(context)?.locale.languageCode != 'en';
    final p = _preview;
    return Scaffold(
      appBar: AppTopBar(title: 'join.title'.tr()),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            AppField(
              controller: _code,
              label: 'join.code'.tr(),
              hint: 'hints.joinCode'.tr(),
              textInputAction: TextInputAction.done,
              maxLength: 12,
              onSubmitted: _lookupQuietly,
              onChanged: (_) {
                if (_preview != null) setState(() => _preview = null);
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton(label: 'join.check'.tr(), onPressed: () => _lookup(_code.text)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _scan,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text('join.scan'.tr()),
                  ),
                ),
              ],
            ),
            if (p != null) ...[
              const SizedBox(height: 20),
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.check_circle, color: context.palette.primary, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'join.matched'.tr(),
                          style: TextStyle(color: context.palette.primary, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(p.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(
                      '${'join.manager'.tr(namedArgs: {'name': p.managerName})} · '
                      '${(p.isDaily ? 'join.perDay' : 'join.perShare').tr(namedArgs: {'amount': money(p.installment, bangla: bangla)})}',
                      style: TextStyle(color: context.palette.muted, height: 1.5),
                    ),
                    if (p.isDaily && p.drawAmount != null)
                      Text(
                        'join.dailyPot'.tr(namedArgs: {'amount': money(p.drawAmount!, bangla: bangla)}),
                        style: TextStyle(color: context.palette.muted, height: 1.5),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              AppButton(label: 'join.send'.tr(), onPressed: _send),
              const SizedBox(height: 10),
              Text(
                'join.note'.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(color: context.palette.muted, height: 1.5),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ScanPage extends StatefulWidget {
  const _ScanPage();

  @override
  State<_ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<_ScanPage> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final v = b.rawValue;
      if (v != null && v.trim().isNotEmpty) {
        _done = true;
        Navigator.of(context).pop(v);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppTopBar(title: 'join.scanTitle'.tr()),
    body: Stack(
      children: [
        MobileScanner(
          controller: _controller,
          onDetect: _onDetect,
          errorBuilder: (context, error) {
            final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
            return EmptyState(
              icon: Icons.no_photography_outlined,
              title: (denied ? 'join.cameraDenied' : 'join.cameraError').tr(),
              action: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: Text('common.ok'.tr())),
            );
          },
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 32,
          child: Text(
            'join.scanHint'.tr(),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.palette.text),
          ),
        ),
      ],
    ),
  );
}
