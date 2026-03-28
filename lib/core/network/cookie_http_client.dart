import 'package:http/http.dart' as http;

/// [http.Client] que acrescenta o cabeçalho `Cookie` a todos os pedidos.
class CookieHttpClient extends http.BaseClient {
  CookieHttpClient(this._inner, {required this.cookieHeader});

  final http.Client _inner;
  final String cookieHeader;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (cookieHeader.isNotEmpty) {
      request.headers['Cookie'] = cookieHeader;
    }
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}
