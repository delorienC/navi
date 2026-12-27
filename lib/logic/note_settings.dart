import 'dart:convert';

/// What the driver decided about sending notes to OpenStreetMap: whether
/// Navi asks before each drive, and what happens when it does not ask.
/// Without an answer nothing is sent.
class NoteSettings {
  /// Ask when the drive starts.
  final bool ask;

  /// The fixed answer, used when [ask] is off: send or do not send.
  final bool send;

  const NoteSettings({this.ask = true, this.send = false});

  NoteSettings copyWith({bool? ask, bool? send}) => NoteSettings(ask: ask ?? this.ask, send: send ?? this.send);

  String encode() => jsonEncode({'ask': ask, 'send': send});

  /// Reads saved settings; anything unreadable gives the default (ask, do not send).
  static NoteSettings decode(String? text) {
    try {
      final m = jsonDecode(text ?? '{}') as Map<String, dynamic>;
      return NoteSettings(ask: m['ask'] is bool ? m['ask'] as bool : true, send: m['send'] == true);
    } catch (_) {
      return const NoteSettings();
    }
  }

  @override
  bool operator ==(Object other) => other is NoteSettings && other.ask == ask && other.send == send;

  @override
  int get hashCode => Object.hash(ask, send);
}
