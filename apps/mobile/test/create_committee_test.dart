import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/committee_repository.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime(2027, 1, 10);

String? v({
  String name = 'মাসিক ৫০০০',
  String inst = '৫০০০',
  Cadence cadence = Cadence.monthlyDay,
  String value = '১০',
  DateTime? first,
}) =>
    validateCreateForm(
      name: name,
      installmentText: inst,
      cadence: cadence,
      cadenceValueText: value,
      firstDraw: first ?? DateTime(2027, 1, 20),
      today: _today,
    );

class CapRemote extends Fake implements CommitteeRemote {
  Map<String, dynamic>? sent;
  @override
  Future<String> createCommittee(Map<String, dynamic> params) async {
    sent = params;
    return 'new-id';
  }

  @override
  Future<List<Map<String, dynamic>>> previewJoinCode(String code) async => [];
  @override
  Future<void> requestJoin(String code) async {}
  @override
  Future<List<Map<String, dynamic>>> myMemberRows() async => [];
  @override
  Future<List<Map<String, dynamic>>> roundsFor(List<String> ids) async => [];
  @override
  Future<List<Map<String, dynamic>>> sharesFor(List<String> ids) async => [];
}

void main() {
  test('valid form (Bangla digits ok) passes', () => expect(v(), isNull));
  test('name required', () => expect(v(name: '  '), 'create.errors.name'));
  test('installment must be a positive number', () {
    expect(v(inst: '0'), 'create.errors.installment');
    expect(v(inst: ''), 'create.errors.installment');
    expect(v(inst: 'abc'), 'create.errors.installment');
    expect(v(inst: '5000'), isNull);
  });
  test('cadence value ranges', () {
    expect(v(value: '32'), 'create.errors.cadence');
    expect(v(value: '০'), 'create.errors.cadence');
    expect(v(value: '31'), isNull);
    expect(v(cadence: Cadence.everyNDays, value: '0'), 'create.errors.cadence');
    expect(v(cadence: Cadence.everyNDays, value: '366'), 'create.errors.cadence');
    expect(v(cadence: Cadence.everyNDays, value: '৭'), isNull);
  });
  test('first draw: not before today, required', () {
    expect(v(first: DateTime(2027, 1, 9)), 'create.errors.firstDraw');
    expect(v(first: DateTime(2027, 1, 10, 0, 0)), isNull);
    expect(
        validateCreateForm(
            name: 'x', installmentText: '1', cadence: Cadence.monthlyDay, cadenceValueText: '1', firstDraw: null),
        'create.errors.firstDraw');
  });

  test('createCommittee sends the exact RPC params and returns the id', () async {
    final r = CapRemote();
    final id = await CommitteeRepository(r).createCommittee(
      name: ' মাসিক ',
      installment: 5000,
      cadence: Cadence.everyNDays,
      cadenceValue: 7,
      firstDraw: DateTime(2027, 1, 5),
      unpaidRule: UnpaidRule.warn,
    );
    expect(id, 'new-id');
    expect(r.sent, {
      'p_name': 'মাসিক',
      'p_installment': 5000,
      'p_cadence': 'every_n_days',
      'p_cadence_value': 7,
      'p_first_draw': '2027-01-05',
      'p_unpaid_rule': 'warn',
    });
  });
}
