import 'package:draw_manager/features/session/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';

AppConfig cfg({String min = '1.0.0', String latest = '1.0.0', bool soft = true, bool maint = false}) => AppConfig(
    latestVersion: latest, minVersion: min, softUpdate: soft, maintenance: maint);

void main() {
  test('no config never blocks', () => expect(gateFor(null, '1.0.0'), GateStatus.ok));
  test('maintenance wins over update', () => expect(gateFor(cfg(maint: true, min: '9.0.0'), '1.0.0'), GateStatus.maintenance));
  test('below min is force update', () => expect(gateFor(cfg(min: '1.2.0'), '1.1.9'), GateStatus.forceUpdate));
  test('at min is ok', () => expect(gateFor(cfg(min: '1.2.0'), '1.2.0'), GateStatus.ok));
  test('soft update only when enabled and behind latest', () {
    expect(softUpdateFor(cfg(latest: '1.3.0'), '1.2.0'), isTrue);
    expect(softUpdateFor(cfg(latest: '1.3.0', soft: false), '1.2.0'), isFalse);
    expect(softUpdateFor(cfg(latest: '1.3.0'), '1.3.0'), isFalse);
  });
  test('AppConfig.fromJson reads support fields', () {
    final c = AppConfig.fromJson({'support_whatsapp': '8801700000000', 'support_email': 'a@b.c', 'maintenance': true});
    expect(c.supportWhatsapp, '8801700000000');
    expect(c.supportEmail, 'a@b.c');
    expect(c.maintenance, isTrue);
  });
  test('MyProfile.fromJson', () {
    final p = MyProfile.fromJson({'id': 'u', 'full_name': 'রহিম', 'phone': '8801712345678', 'must_change_password': true});
    expect(p.mustChangePassword, isTrue);
    expect(p.isBlocked, isFalse);
  });
}
