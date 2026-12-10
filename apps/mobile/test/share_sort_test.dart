import 'package:draw_manager/features/committees/committee_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _Remote extends Fake implements CommitteeRemote {
  @override
  Future<List<Map<String, dynamic>>> memberRows(String committeeId) async => [
        {
          'id': 'm1',
          'user_id': 'u1',
          'display_name': 'রহিম',
          'role': 'member',
          'status': 'approved',
          'shares': [
            for (final l in ['রহিম-১০', 'রহিম-২', 'রহিম-১', 'রহিম-১১'])
              {'id': l, 'member_id': 'm1', 'label': l},
          ],
        },
      ];
}

void main() {
  test('shares sort by their numeric suffix, so 2 comes before 10', () async {
    final m = (await CommitteeRepository(_Remote()).members('c1')).single;
    expect(m.shares.map((s) => s.label), ['রহিম-১', 'রহিম-২', 'রহিম-১০', 'রহিম-১১']);
  });

  test('a label with no suffix sorts before suffixed ones', () {
    expect(compareShareLabels('রহিম', 'রহিম-১'), lessThan(0));
    expect(compareShareLabels('রহিম-২', 'রহিম-১০'), lessThan(0));
  });
}
