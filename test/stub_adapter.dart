import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Answers Dio requests with canned JSON instead of the network.
///
/// [respond] returns the JSON body, a `(status, body)` record for an
/// error status, or a [DioExceptionType] to fail the request.
class StubAdapter implements HttpClientAdapter {
  StubAdapter(this.respond);

  final Object? Function(RequestOptions request) respond;
  final requests = <Uri>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    final body = respond(options);
    if (body is DioExceptionType) {
      throw DioException(requestOptions: options, type: body);
    }
    final (status, json) = body is (int, Object) ? body : (200, body);
    return ResponseBody.fromString(
      jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
