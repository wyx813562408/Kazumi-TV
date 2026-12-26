import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/modules/roads/road_module.dart';
import 'package:kazumi/services/player/tv_episode_match.dart';

void main() {
  Road road(List<String> labels, [List<String>? pages]) => Road(
    name: '线路',
    identifier: labels,
    data: pages ?? List.generate(labels.length, (i) => '/play/$i'),
  );

  test('auto-switch keeps season and title qualifiers', () {
    const title = '葬送的芙莉莲 第二季';
    for (final suffix in ['第2季', 'Season 2', ' SEASON 02 ']) {
      expect(tvSameShow(title, '葬送的芙莉莲$suffix'), isTrue);
    }
    expect(tvSameShow('Anime 第十二季', 'ANIME season 12'), isTrue);
    for (final suffix in ['', '第一季', '第二季 剧场版', '第二季番外', '第二季OVA']) {
      expect(tvSameShow(title, '葬送的芙莉莲$suffix'), isFalse);
    }
    expect(tvSameShow(' ', ''), isFalse);
  });

  test('episode matching returns the new 1-based position, never a guess', () {
    for (final label in ['第01集', '1', 'EP01', '第 1 话']) {
      expect(tvMatchingEpisode(label, road(['3', '2', 'ep 001'])), 3);
      expect(tvMatchingEpisode('1', road(['第10集', label])), 2);
    }
    expect(tvMatchingEpisode('第1集', road(['第2集'])), isNull);
  });

  test('specials only match their own label', () {
    for (final special in ['SP01', 'OVA 1', '第1集预告', '第1.5话', '第1集上']) {
      expect(tvMatchingEpisode(special, road(['1'])), isNull);
      expect(tvMatchingEpisode('1', road([special])), isNull);
    }
    expect(tvMatchingEpisode('SP01', road(['OVA01', 'sp 01'])), 2);
  });

  test('skip missing, malformed and unmatched label/address pairs', () {
    expect(tvMatchingEpisode(' ', road([''])), isNull);
    expect(tvMatchingEpisode('1', road(['EP1'], [])), isNull);
    expect(tvMatchingEpisode('1', road([], ['/1'])), isNull);
    final candidate = road(
      ['1', '1', '1', '1', 'EP1'],
      [' ', '#', 'javascript:void(0)', 'https://', 'https://show.invalid/1'],
    );
    expect(tvMatchingEpisode('第01话', candidate), 5);
  });
}
