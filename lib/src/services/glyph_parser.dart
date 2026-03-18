import '../models/glyph_models.dart';

class GlyphParser {
  static const String sendGlyph = '\u2192';
  static const String requestGlyph = '\u2190';
  static const String confirmGlyph = '\u2713';
  static const String rejectGlyph = '\u2715';
  static const String voteGlyph = '\u{1F5F3}';
  static const String logGlyph = '\u25A1';
  static const String messageGlyph = '\u2709';
  static const String userGlyph = '\u{1F464}';
  static const String groupGlyph = '\u{1F465}';

  static const Map<String, GlyphAction> _actions = <String, GlyphAction>{
    sendGlyph: GlyphAction.send,
    requestGlyph: GlyphAction.request,
    confirmGlyph: GlyphAction.confirm,
    rejectGlyph: GlyphAction.reject,
    voteGlyph: GlyphAction.vote,
    logGlyph: GlyphAction.log,
    messageGlyph: GlyphAction.message,
  };

  ParsedGlyphCommand parse(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw GlyphParseException('Command cannot be empty.');
    }

    final tokens = trimmed.split(RegExp(r'\s+'));
    if (tokens.length < 2) {
      throw GlyphParseException('Expected at least 2 glyph tokens.');
    }

    final action = _actions[tokens.first];
    if (action == null) {
      throw GlyphParseException('Unsupported action glyph.');
    }

    return switch (action) {
      GlyphAction.send || GlyphAction.request => _parseTransfer(action, tokens),
      GlyphAction.vote => _parseVote(tokens),
      GlyphAction.log => _parseLog(tokens),
      GlyphAction.confirm || GlyphAction.reject => _parseDecision(action, tokens),
      GlyphAction.message => _parseMessage(trimmed),
    };
  }

  ParsedGlyphCommand _parseTransfer(GlyphAction action, List<String> tokens) {
    if (tokens.length != 3) {
      throw GlyphParseException('Transfer commands require target and value.');
    }
    final target = _parseTarget(tokens[1]);
    final value = int.tryParse(tokens[2]);
    if (value == null || value <= 0) {
      throw GlyphParseException('Transfer value must be a positive integer.');
    }
    return ParsedGlyphCommand(
      action: action,
      target: target.value,
      targetKind: target.kind,
      value: value,
    );
  }

  ParsedGlyphCommand _parseVote(List<String> tokens) {
    if (tokens.length != 3) {
      throw GlyphParseException('Vote commands require subject and state.');
    }
    return ParsedGlyphCommand(
      action: GlyphAction.vote,
      target: tokens[1],
      targetKind: GlyphTargetKind.item,
      state: _parseState(tokens[2]),
    );
  }

  ParsedGlyphCommand _parseLog(List<String> tokens) {
    if (tokens.length != 3) {
      throw GlyphParseException('Log commands require item and state.');
    }
    if (!RegExp(r'^\d+$').hasMatch(tokens[1])) {
      throw GlyphParseException('Log item must be numeric.');
    }
    return ParsedGlyphCommand(
      action: GlyphAction.log,
      target: tokens[1],
      targetKind: GlyphTargetKind.item,
      state: _parseState(tokens[2]),
    );
  }

  ParsedGlyphCommand _parseDecision(GlyphAction action, List<String> tokens) {
    if (tokens.length != 2) {
      throw GlyphParseException('Decision commands require a target.');
    }
    final target = _parseTarget(tokens[1]);
    return ParsedGlyphCommand(
      action: action,
      target: target.value,
      targetKind: target.kind,
      state: action == GlyphAction.confirm ? 'CONFIRM' : 'REJECT',
    );
  }

  ParsedGlyphCommand _parseMessage(String input) {
    final match = RegExp('^$messageGlyph\\s+(\\S+)\\s+(.+)\$', unicode: true).firstMatch(input);
    if (match == null) {
      throw GlyphParseException('Message commands require a target and message body.');
    }
    final target = _parseTarget(match.group(1)!);
    final text = match.group(2)!.trim();
    if (text.isEmpty) {
      throw GlyphParseException('Message body cannot be empty.');
    }
    if (text.length > 30) {
      throw GlyphParseException('Message body must be 30 characters or fewer.');
    }
    return ParsedGlyphCommand(
      action: GlyphAction.message,
      target: target.value,
      targetKind: target.kind,
      text: text,
    );
  }

  _ParsedTarget _parseTarget(String token) {
    final userMatch =
        RegExp('^$userGlyph([A-Za-z0-9_-]+)\$', unicode: true).firstMatch(token);
    if (userMatch != null) {
      return _ParsedTarget(
        value: userMatch.group(1)!,
        kind: GlyphTargetKind.peer,
      );
    }
    if (token == '${groupGlyph}G') {
      return const _ParsedTarget(
        value: 'G',
        kind: GlyphTargetKind.group,
      );
    }
    throw GlyphParseException('Unsupported target glyph.');
  }

  String _parseState(String token) {
    return switch (token) {
      confirmGlyph => 'CONFIRM',
      rejectGlyph => 'REJECT',
      _ => throw GlyphParseException('Unsupported state glyph.'),
    };
  }
}

class _ParsedTarget {
  const _ParsedTarget({
    required this.value,
    required this.kind,
  });

  final String value;
  final GlyphTargetKind kind;
}
