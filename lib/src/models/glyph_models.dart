enum GlyphAction { send, request, confirm, reject, vote, log, message }

enum GlyphTargetKind { peer, group, item }

class ParsedGlyphCommand {
  const ParsedGlyphCommand({
    required this.action,
    required this.target,
    this.targetKind = GlyphTargetKind.peer,
    this.value,
    this.state,
    this.text,
  });

  final GlyphAction action;
  final String target;
  final GlyphTargetKind targetKind;
  final int? value;
  final String? state;
  final String? text;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'action': action.name.toUpperCase(),
        'target': target,
        'targetKind': targetKind.name.toUpperCase(),
        'value': value,
        'state': state,
        'text': text,
      };

  factory ParsedGlyphCommand.fromJson(Map<String, dynamic> json) {
    final actionName = (json['action'] as String).toLowerCase();
    return ParsedGlyphCommand(
      action: GlyphAction.values.firstWhere((value) => value.name == actionName),
      target: json['target'] as String,
      targetKind: _parseTargetKind(json['targetKind'] as String?),
      value: json['value'] as int?,
      state: json['state'] as String?,
      text: json['text'] as String?,
    );
  }

  static GlyphTargetKind _parseTargetKind(String? raw) {
    if (raw == null) {
      return GlyphTargetKind.peer;
    }
    final normalized = raw.toLowerCase();
    return GlyphTargetKind.values.firstWhere(
      (value) => value.name == normalized,
      orElse: () => GlyphTargetKind.peer,
    );
  }
}

class GlyphParseException implements Exception {
  GlyphParseException(this.message);

  final String message;

  @override
  String toString() => message;
}
