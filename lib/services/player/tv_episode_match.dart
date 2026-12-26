import 'package:kazumi/modules/roads/road_module.dart';

final _space = RegExp(r'\s+');
final _season = RegExp(
  r'第(\d{1,2}|[一二三四五六七八九]|[一二三四五六七八九]?十[一二三四五六七八九]?)季'
  r'|season(\d{1,2})(?!\d)',
);
final _regularEpisode = RegExp(r'^(?:第|ep)?0*([1-9]\d*)(?:集|话|話)?$');

String _compact(String value) => value.toLowerCase().replaceAll(_space, '');

int _seasonNumber(String value) {
  final number = int.tryParse(value);
  if (number != null) return number;
  const digits = '零一二三四五六七八九';
  final parts = value.split('十');
  if (parts.length == 1) return digits.indexOf(value);
  final tens = parts.first.isEmpty ? 1 : digits.indexOf(parts.first);
  final ones = parts.last.isEmpty ? 0 : digits.indexOf(parts.last);
  return tens * 10 + ones;
}

String _titleKey(String title) => _compact(title).replaceAllMapped(
  _season,
  (match) => '第${_seasonNumber(match[1] ?? match[2]!)}季',
);

/// Preserve subtitles, movie and special markers, and explicit season numbers.
bool tvSameShow(String selectedTitle, String candidateTitle) {
  final selected = _titleKey(selectedTitle);
  return selected.isNotEmpty && selected == _titleKey(candidateTitle);
}

String _episodeKey(String value) {
  final label = _compact(value);
  return _regularEpisode.firstMatch(label)?[1] ?? label;
}

bool _hasPage(String value) {
  final address = value.trim();
  if (address.isEmpty || address.startsWith('#')) return false;
  final uri = Uri.tryParse(address);
  if (uri == null) return false;
  if (!uri.hasScheme) return uri.path.isNotEmpty || uri.hasQuery;
  return (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty;
}

/// Return the 1-based position on the candidate road. Only complete regular
/// episode labels are interchangeable. Specials must match by their full label.
int? tvMatchingEpisode(String selectedLabel, Road candidate) {
  final selected = _episodeKey(selectedLabel);
  if (selected.isEmpty) return null;
  final labels = candidate.identifier;
  final pages = candidate.data;
  for (var i = 0; i < labels.length && i < pages.length; i++) {
    if (_episodeKey(labels[i]) == selected && _hasPage(pages[i])) return i + 1;
  }
  return null;
}
