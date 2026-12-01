import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class PublicPageFailure implements Exception {
  const PublicPageFailure(this.message);
  final String message;
}

Future<(Uri, String)> readPublicHtml(
  Uri uri, {
  bool Function(Uri)? allowRedirect,
}) async {
  final (finalUri, bytes) = await _read(
    uri,
    types: const {'text/html'},
    limit: 2 * 1024 * 1024,
    allowRedirect: allowRedirect,
  );
  return (finalUri, utf8.decode(bytes));
}

Future<Object?> readPublicJsonForm(
  Uri uri, {
  required Uri referrer,
  required Map<String, String> fields,
}) async {
  final (_, bytes) = await _read(
    uri,
    types: const {'application/json', 'text/html'},
    limit: 2 * 1024 * 1024,
    referrer: referrer,
    fields: fields,
  );
  try {
    return jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw const PublicPageFailure('댓글 응답을 읽을 수 없습니다.');
  }
}

Future<Uint8List> readPublicImage(Uri uri, {required Uri referrer}) async {
  final (_, bytes) = await _read(
    uri,
    types: const {
      'image/jpeg',
      'image/png',
      'image/gif',
      'image/webp',
      'image/avif',
      'application/octet-stream',
    },
    limit: 5 * 1024 * 1024,
    referrer: referrer,
  );
  if (!_hasImageSignature(bytes)) {
    throw const PublicPageFailure('지원하지 않는 이미지 형식입니다.');
  }
  return bytes;
}

bool _hasImageSignature(Uint8List bytes) {
  bool startsWith(List<int> signature, [int offset = 0]) {
    if (bytes.length < offset + signature.length) return false;
    for (var i = 0; i < signature.length; i++) {
      if (bytes[offset + i] != signature[i]) return false;
    }
    return true;
  }

  return startsWith(const [0xff, 0xd8, 0xff]) ||
      startsWith(const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]) ||
      startsWith('GIF87a'.codeUnits) ||
      startsWith('GIF89a'.codeUnits) ||
      (startsWith('RIFF'.codeUnits) && startsWith('WEBP'.codeUnits, 8)) ||
      (startsWith('ftyp'.codeUnits, 4) &&
          (startsWith('avif'.codeUnits, 8) || startsWith('avis'.codeUnits, 8)));
}

Future<(Uri, Uint8List)> _read(
  Uri uri, {
  required Set<String> types,
  required int limit,
  bool Function(Uri)? allowRedirect,
  Uri? referrer,
  Map<String, String>? fields,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    return await _request(client, uri, types, limit, allowRedirect,
            referrer: referrer, fields: fields)
        .timeout(
      const Duration(seconds: 12),
      onTimeout: () =>
          throw const PublicPageFailure('응답이 늦어지고 있습니다. 잠시 뒤 다시 시도해 주세요.'),
    );
  } finally {
    client.close(force: true);
  }
}

Future<(Uri, Uint8List)> _request(
  HttpClient client,
  Uri uri,
  Set<String> types,
  int limit,
  bool Function(Uri)? allowRedirect, {
  Uri? referrer,
  Map<String, String>? fields,
}) async {
  final request =
      await (fields == null ? client.getUrl(uri) : client.postUrl(uri));
  request.followRedirects = false;
  request.headers.set(HttpHeaders.acceptHeader, types.join(', '));
  if (referrer != null) {
    request.headers.set(HttpHeaders.refererHeader, referrer.toString());
  }
  if (fields != null) {
    request.headers.contentType =
        ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
    if (referrer != null) {
      request.headers.set('Origin', referrer.origin);
      if (referrer.origin == uri.origin) {
        request.headers.set('X-Requested-With', 'XMLHttpRequest');
      }
    }
    request.write(Uri(queryParameters: fields).query);
  }
  final response = await request.close();
  final location = response.headers.value(HttpHeaders.locationHeader);
  if (response.isRedirect && location != null && allowRedirect != null) {
    final target = uri.resolve(location);
    if (allowRedirect(target)) {
      await response.drain<void>();
      return _request(client, target, types, limit, null);
    }
  }
  if (response.statusCode == 429) {
    throw const PublicPageFailure('커뮤니티의 요청 한도에 도달했습니다. 잠시 뒤 다시 시도해 주세요.');
  }
  if (response.statusCode == 401 || response.statusCode == 403) {
    throw const PublicPageFailure('커뮤니티가 이 요청을 제한했습니다.');
  }
  if (response.statusCode == 404 || response.statusCode == 410) {
    throw const PublicPageFailure('삭제되었거나 찾을 수 없는 페이지입니다.');
  }
  if (response.statusCode != 200 ||
      !types.contains(response.headers.contentType?.mimeType)) {
    throw const PublicPageFailure('커뮤니티에서 이 화면을 불러오지 못했습니다.');
  }

  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response) {
    if (bytes.length + chunk.length > limit) {
      throw const PublicPageFailure('응답이 너무 커서 불러오지 못했습니다.');
    }
    bytes.add(chunk);
  }
  return (uri, bytes.takeBytes());
}
