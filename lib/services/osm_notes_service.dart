import 'dart:async';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'bounded_client.dart';

/// Why a note could not be sent.
enum NoteFailure {
  /// No connection or no answer in time.
  offline,

  /// The server answered with a 4xx (also 401 and 403 if it refuses
  /// anonymous notes) or 429.
  rejected,

  /// Anything else (5xx, an answer that cannot be read).
  failed,
}

/// The result of sending one note: [id] is the note number if the answer
/// carried one, [failure] is set if it was not sent.
class NoteResult {
  final int? id;
  final NoteFailure? failure;

  const NoteResult.sent([this.id]) : failure = null;
  const NoteResult.failed(NoteFailure this.failure) : id = null;

  bool get ok => failure == null;
}

/// Sends a public note to OpenStreetMap without an account. It only does so
/// when [send] is called, which the app calls after the driver tapped "send".
class OsmNotesService {
  final http.Client _client;
  final String baseUrl;
  final Duration timeout;

  OsmNotesService({http.Client? client, String? baseUrl, this.timeout = const Duration(seconds: 20)})
    : _client = BoundedClient(client ?? http.Client()),
      baseUrl = baseUrl ?? ApiConfig.osmApiBase;

  /// Creates a note at [lat], [lon] with [text]. Never throws.
  Future<NoteResult> send(double lat, double lon, String text) async {
    try {
      final res = await _client
          .post(
            Uri.parse('$baseUrl/api/0.6/notes'),
            headers: {'User-Agent': ApiConfig.userAgent},
            body: {'lat': '$lat', 'lon': '$lon', 'text': text},
          )
          .timeout(timeout);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return NoteResult.sent(parseNoteId(res.body));
      }
      if (res.statusCode >= 400 && res.statusCode < 500) {
        return const NoteResult.failed(NoteFailure.rejected);
      }
      return const NoteResult.failed(NoteFailure.failed);
    } on TimeoutException {
      return const NoteResult.failed(NoteFailure.offline);
    } on http.ClientException {
      return const NoteResult.failed(NoteFailure.offline);
    } catch (e) {
      // dart:io SocketException and the like: no connection.
      return NoteResult.failed(e.runtimeType.toString().contains('Socket') ? NoteFailure.offline : NoteFailure.failed);
    }
  }

  /// The note number in an answer (XML `<id>123</id>` or JSON `"id": 123`),
  /// null if there is none.
  static int? parseNoteId(String body) {
    final m = RegExp(r'<id>(\d+)</id>').firstMatch(body) ?? RegExp(r'"id"\s*:\s*(\d+)').firstMatch(body);
    return m == null ? null : int.tryParse(m.group(1)!);
  }
}
