import 'package:kazumi/modules/bangumi/bangumi_item.dart';

// 0 selects the full week. Other values follow DateTime.weekday (Mon–Sun).
String tvDayLabel(int day, int today) {
  if (day == 0) return '全周';
  return day == today ? '今天' : '周${'一二三四五六日'[day - 1]}';
}

({List<BangumiItem> items, Map<int, String> dayLabels}) tvWeek(
  List<List<BangumiItem>> calendar, {
  required int today,
  int day = 0,
}) {
  if (day != 0) {
    return (items: calendar[day - 1], dayLabels: const <int, String>{});
  }
  final items = <BangumiItem>[];
  final dayLabels = <int, String>{};
  for (var offset = 0; offset < 7; offset++) {
    final index = (today - 1 + offset) % 7;
    // The calendar gives the scheduled day. The subject's premiere date
    // can fall on another weekday, especially for rescheduled episodes.
    final label = tvDayLabel(index + 1, today);
    for (final item in calendar[index]) {
      if (dayLabels.containsKey(item.id)) continue;
      items.add(item);
      dayLabels[item.id] = label;
    }
  }
  return (items: items, dayLabels: dayLabels);
}
