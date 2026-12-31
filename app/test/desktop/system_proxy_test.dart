// The proxy that is set in Windows, for downloads and reports.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rife_panel/src/desktop/system_proxy.dart';

void main() {
  final site = Uri.parse('https://files.example.com/a');

  test('what Windows says of proxies is understood', () {
    for (final (proxies, expected) in [
      ('127.0.0.1:7890', 'PROXY 127.0.0.1:7890'),
      ('http://proxy.test:8080', 'PROXY proxy.test:8080'),
      ('proxy.test', 'PROXY proxy.test:80'),
      ('http=a.test:1;https=b.test:2;socks=c.test:3', 'PROXY b.test:2'),
      ('a.test:1; b.test:2', 'PROXY a.test:1; PROXY b.test:2'), // from a script
      ('http=a.test:1', 'DIRECT'),
      ('socks=c.test:3', 'DIRECT'),
      ('', 'DIRECT'),
    ]) {
      expect(proxyIn(proxies, '', site), expected, reason: proxies);
    }
  });

  test('hosts that are to be reached without one are', () {
    String way(String address, String bypass) => proxyIn('p.test:1', bypass, Uri.parse(address));
    expect(way('https://files.example.com', 'other.com; *.example.com'), 'DIRECT');
    expect(way('https://files.example.com', 'example.com;<local>;10.*'), 'PROXY p.test:1');
    expect(way('http://10.0.0.7', '10.*'), 'DIRECT');
    expect(way('http://nas', '<local>'), 'DIRECT');
    expect(way('http://127.0.0.1:80', ''), 'DIRECT');
  });

  // It changes the settings of whoever runs it
  test('a proxy and a script that are set in Windows are used', () async {
    const key = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings';
    Future<void> reg(List<String> arguments) async {
      final done = await Process.run('reg', arguments);
      expect(done.exitCode, 0, reason: '${done.stderr}');
    }

    Future<void> set(String name, String type, String value) =>
        reg(['add', key, '/v', name, '/t', type, '/d', value, '/f']);
    await set('ProxyServer', 'REG_SZ', 'set.test:7890');
    await set('ProxyOverride', 'REG_SZ', '*.example.org');
    await set('ProxyEnable', 'REG_DWORD', '1');
    expect(await systemProxy(site), 'PROXY set.test:7890');
    expect(await systemProxy(Uri.parse('https://a.example.org')), 'DIRECT');

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) {
      request.response
        ..headers.set('content-type', 'application/x-ns-proxy-autoconfig')
        ..write(
          'function FindProxyForURL(url, host) { return host == "files.example.com" ? "PROXY pac.test:1" : "DIRECT"; }',
        )
        ..close();
    });
    await set('AutoConfigURL', 'REG_SZ', 'http://127.0.0.1:${server.port}/proxy.pac');
    expect(await systemProxy(site), 'PROXY pac.test:1');
    expect(await systemProxy(Uri.parse('https://other.example.com')), 'DIRECT');
    await reg(['delete', key, '/v', 'AutoConfigURL', '/f']);
    await set('ProxyEnable', 'REG_DWORD', '0');
    expect(await systemProxy(site), 'DIRECT');
  }, skip: !Platform.isWindows || Platform.environment['GITHUB_ACTIONS'] != 'true');
}
