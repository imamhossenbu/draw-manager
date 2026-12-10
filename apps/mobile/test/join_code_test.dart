import 'package:draw_manager/core/errors.dart';
import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/committee_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeRemote extends Fake implements CommitteeRemote {
  List<Map<String, dynamic>> preview = [];
  final calls = <String>[];
  @override
  Future<List<Map<String, dynamic>>> previewJoinCode(String code) async {
    calls.add('preview:$code');
    return preview;
  }

  @override
  Future<void> requestJoin(String code) async => calls.add('join:$code');
  @override
  Future<String> createCommittee(Map<String, dynamic> params) async => throw UnimplementedError();
  @override
  Future<List<Map<String, dynamic>>> myMemberRows() async => [];
  @override
  Future<List<Map<String, dynamic>>> roundsFor(List<String> ids) async => [];
  @override
  Future<List<Map<String, dynamic>>> sharesFor(List<String> ids) async => [];
}

void main() {
  test('normalizeJoinCode gives one form for every way of typing it', () {
    for (final s in ['DRW-4K7P', 'drw-4k7p ', 'DRW4K7P', '4k7p', ' drw 4k7p', '4K 7P']) {
      expect(normalizeJoinCode(s), 'DRW-4K7P');
    }
    expect(normalizeJoinCode('  '), '');
    expect(normalizeJoinCode('DRWD'), 'DRW-DRWD'); // a bare body starting with DRW is kept
  });

  test('previewJoinCode sends the normalized code and parses the row', () async {
    final r = FakeRemote()
      ..preview = [
        {'committee_id': 'c1', 'name': 'মাসিক', 'manager_name': 'করিম', 'installment': 5000, 'status': 'setup'}
      ];
    final p = await CommitteeRepository(r).previewJoinCode('drw 4k7p');
    expect(r.calls, ['preview:DRW-4K7P']);
    expect((p.committeeId, p.name, p.managerName, p.installment, p.status),
        ('c1', 'মাসিক', 'করিম', 5000, CommitteeStatus.setup));
  });

  test('empty preview result is INVALID_CODE', () async {
    expect(CommitteeRepository(FakeRemote()).previewJoinCode('DRW-AAAA'), throwsA(isA<AppException>().having((e) => e.code, 'code', 'INVALID_CODE')));
  });

  test('requestJoin normalizes too', () async {
    final r = FakeRemote();
    await CommitteeRepository(r).requestJoin('4k7p');
    expect(r.calls, ['join:DRW-4K7P']);
  });
}
