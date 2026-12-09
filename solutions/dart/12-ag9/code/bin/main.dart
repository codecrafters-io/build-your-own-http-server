import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 4221);
  await for (final client in server) {
    var buffered = <int>[];
    client.listen((chunk) {
      buffered.addAll(chunk);
      while (true) {
        final text = latin1.decode(buffered);
        final boundary = text.indexOf('\r\n\r\n');
        if (boundary < 0) return;
        final lines = text.substring(0, boundary).split('\r\n');
        final words = lines.first.split(' ');
        if (words.length < 2) { client.destroy(); return; }
        final path = words[1];
        final headers = <String, String>{};
        for (final line in lines.skip(1)) {
          final colon = line.indexOf(':');
          if (colon >= 0) headers[line.substring(0, colon).toLowerCase()] = line.substring(colon + 1).trim();
        }
        final length = int.tryParse(headers['content-length'] ?? '0');
        if (length == null || length < 0) { client.destroy(); return; }
        if (buffered.length < boundary + 4 + length) return;
        buffered = buffered.sublist(boundary + 4 + length);
        final body = utf8.encode(path.startsWith('/echo/') ? path.substring(6) : path == '/user-agent' ? headers['user-agent'] ?? '' : '');
        final status = path == '/' || path.startsWith('/echo/') || path == '/user-agent' ? '200 OK' : '404 Not Found';
        final encoding = false && headers['accept-encoding'] == 'gzip' ? 'Content-Encoding: gzip\r\n' : '';
        final closing = headers['connection']?.toLowerCase() == 'close';
        final connection = closing ? 'Connection: close\r\n' : '';
        client.add(utf8.encode('HTTP/1.1 $status\r\nContent-Type: text/plain\r\nContent-Length: ${body.length}\r\n$encoding$connection\r\n'));
        client.add(body);
        if (closing) { client.close(); return; }
      }
    }, onError: (Object error) => stderr.writeln(error), onDone: client.destroy);
  }
}
