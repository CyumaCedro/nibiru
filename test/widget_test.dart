import 'package:flutter_test/flutter_test.dart';
import 'package:nibiru/src/models/glyph_models.dart';
import 'package:nibiru/src/services/glyph_parser.dart';

void main() {
  group('GlyphParser', () {
    final parser = GlyphParser();

    test('parses send command', () {
      final parsed = parser.parse('\u2192 \u{1F464}peer-42 50');
      expect(parsed.action, GlyphAction.send);
      expect(parsed.target, 'peer-42');
      expect(parsed.targetKind, GlyphTargetKind.peer);
      expect(parsed.value, 50);
    });

    test('parses vote command', () {
      final parsed = parser.parse('\u{1F5F3} 1 \u2713');
      expect(parsed.action, GlyphAction.vote);
      expect(parsed.target, '1');
      expect(parsed.state, 'CONFIRM');
    });

    test('parses short message command', () {
      final parsed = parser.parse('\u2709 \u{1F464}peer-42 hello there');
      expect(parsed.action, GlyphAction.message);
      expect(parsed.target, 'peer-42');
      expect(parsed.text, 'hello there');
    });

    test('rejects invalid amount', () {
      expect(
        () => parser.parse('\u2192 \u{1F464}A nope'),
        throwsA(isA<GlyphParseException>()),
      );
    });

    test('rejects messages longer than 30 chars', () {
      expect(
        () => parser.parse('\u2709 \u{1F464}peer-42 this message is definitely too long'),
        throwsA(isA<GlyphParseException>()),
      );
    });
  });
}
