import 'package:http/http.dart' as http;

import 'package:chat_minimo_flutter/data/network/sse_http_client_io.dart'
    if (dart.library.html) 'package:chat_minimo_flutter/data/network/sse_http_client_web.dart'
    as impl;

http.Client createSseHttpClient() => impl.createSseHttpClient();
