import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/pages/timeline/tv_week.dart';

BangumiItem _item(int id) => BangumiItem.fromJson({
  'id': id,
  'name': '番剧 $id',
  'rating': <String, dynamic>{},
  'images': <String, String>{},
});

void main() {
  test(
    'TV filters start with the whole week and keep Monday to Sunday order',
    () {
      expect(List.generate(8, (day) => tvDayLabel(day, DateTime.thursday)), [
        '全周',
        '周一',
        '周二',
        '周三',
        '今天',
        '周五',
        '周六',
        '周日',
      ]);
    },
  );

  test('TV week starts today, wraps to Monday and keeps each day in order', () {
    final calendar = List.generate(7, (i) => [_item(i + 1)]);
    calendar[6].insert(0, _item(9));
    final week = tvWeek(calendar, today: DateTime.saturday);
    expect(week.items.map((item) => item.id), [6, 9, 7, 1, 2, 3, 4, 5]);
    expect(week.dayLabels, {
      6: '今天',
      9: '周日',
      7: '周日',
      1: '周一',
      2: '周二',
      3: '周三',
      4: '周四',
      5: '周五',
    });
  });

  test('TV week keeps the next airing and preserves single-day results', () {
    final calendar = List.generate(7, (_) => <BangumiItem>[]);
    final first = _item(4);
    final repeat = _item(4);
    calendar[6].addAll([first, _item(4)]);
    calendar[0].add(repeat);
    final week = tvWeek(calendar, today: DateTime.friday);
    expect(week.items, [first]);
    expect(week.dayLabels, {4: '周日'});
    final monday = tvWeek(
      calendar,
      today: DateTime.friday,
      day: DateTime.monday,
    );
    expect(monday.items, [repeat]);
    expect(monday.dayLabels, isEmpty);
  });

  test('TV week can be empty while loading or after filtering', () {
    final calendar = List.generate(7, (_) => <BangumiItem>[]);
    final week = tvWeek(calendar, today: DateTime.sunday);
    expect(week.items, isEmpty);
    expect(week.dayLabels, isEmpty);
  });
}
