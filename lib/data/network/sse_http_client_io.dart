import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

http.Client createSseHttpClient() {
  final hc = HttpClient();
  hc.connectionTimeout = const Duration(seconds: 60);
  hc.idleTimeout = const Duration(hours: 24);
  return IOClient(hc);
}
