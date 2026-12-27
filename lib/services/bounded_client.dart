import 'package:http/http.dart' as http;

/// The most a service may answer with: far above what a long route or a dense
/// town needs. The road files are larger; they are streamed to disk and do not
/// pass through here.
const maxResponseBytes = 32 * 1024 * 1024;

/// A service answered with more than it can sensibly have to say.
class ResponseTooLarge implements Exception {
  @override
  String toString() => 'answer too large';
}

/// Breaks off an answer that grows past [limit], before it fills the memory.
class BoundedClient extends http.BaseClient {
  final http.Client _inner;
  final int limit;
  BoundedClient(this._inner, {this.limit = maxResponseBytes});

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final res = await _inner.send(request);
    return http.StreamedResponse(
      _bounded(res.stream),
      res.statusCode,
      contentLength: res.contentLength,
      request: res.request,
      headers: res.headers,
      isRedirect: res.isRedirect,
      persistentConnection: res.persistentConnection,
      reasonPhrase: res.reasonPhrase,
    );
  }

  Stream<List<int>> _bounded(Stream<List<int>> body) async* {
    var got = 0;
    await for (final chunk in body) {
      got += chunk.length;
      if (got > limit) throw ResponseTooLarge();
      yield chunk;
    }
  }

  @override
  void close() => _inner.close();
}
