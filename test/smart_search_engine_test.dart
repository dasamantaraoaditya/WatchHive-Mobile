import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/features/search/services/smart_search_engine.dart';

void main() {
  group('SmartSearchEngine golden typo & normalization criteria', () {
    final engine = SmartSearchEngine.instance;

    test('normalizes punctuation, middle dots, and diacritics', () {
      expect(SmartSearchEngine.normalizeCompact('WALL·E'), 'walle');
      expect(SmartSearchEngine.normalizeCompact('WALL-E'), 'walle');
      expect(
        SmartSearchEngine.normalizeText('Joker: Folie à Deux'),
        'joker folie a deux',
      );
    });

    test('strips domain suffixes like movie and trailer', () {
      expect(SmartSearchEngine.stripDomainSuffixes('walle movie'), 'walle');
      expect(
        SmartSearchEngine.stripDomainSuffixes('inception hd trailer'),
        'inception',
      );
    });

    test('scales max edit distance by token length', () {
      expect(SmartSearchEngine.maxEditDistanceForLength(2), 0);
      expect(SmartSearchEngine.maxEditDistanceForLength(3), 0);
      expect(SmartSearchEngine.maxEditDistanceForLength(5), 1);
      expect(SmartSearchEngine.maxEditDistanceForLength(8), 2);
    });

    test('matches phonetic Soundex codes', () {
      expect(
        SmartSearchEngine.soundex('Tenet'),
        SmartSearchEngine.soundex('Teneet'),
      );
      expect(
        SmartSearchEngine.soundex('Knives'),
        SmartSearchEngine.soundex('Nives'),
      );
    });

    test('resolves golden typo cases and rejects short/nonsense queries', () {
      expect(engine.findBestCorrection('walle'), 'WALL-E');
      expect(engine.findBestCorrection('walle movie'), 'WALL-E');
      expect(engine.findBestCorrection('spiderman'), 'Spider-Man');
      expect(engine.findBestCorrection('inceptin'), 'Inception');
      expect(engine.findBestCorrection('avngers'), 'Avengers');
      expect(engine.findBestCorrection('up'), isNull);
      expect(engine.findBestCorrection('it'), isNull);
      expect(engine.findBestCorrection('pi'), isNull);
      expect(engine.findBestCorrection('zxqvbnm'), isNull);
    });
  });
}
