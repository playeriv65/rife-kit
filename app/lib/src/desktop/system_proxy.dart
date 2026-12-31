import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

/// The way to [address], as `HttpClient.findProxy` wants it: what the environment says, else on Windows what is set there. A redirect may need another way.
/// Never into the log: it can have a name and a password.
Future<String> systemProxy(Uri address) async {
  final given = HttpClient.findProxyFromEnvironment(address);
  // A script for proxies is fetched for this, which takes seconds where nothing answers
  return given != 'DIRECT' || !Platform.isWindows ? given : Isolate.run(() => _ofWindows(address));
}

/// What went wrong with a connection, without the texts of Dart, which name the proxy.
String reasonOf(Exception e) => switch (e) {
  SocketException(:final osError?) || TlsException(:final osError?) => '${e.runtimeType}: ${osError.message}',
  _ => '${e.runtimeType}',
};

/// The same out of [proxies], in the form of Windows: `host:port`, or `http=host:port;https=host:port`. [bypass]: hosts without one, `*.example.com;<local>`.
/// Dart has no SOCKS.
String proxyIn(String proxies, String bypass, Uri address) {
  if (_isPast(bypass, address)) return 'DIRECT';
  final ways = [
    for (final one in proxies.split(RegExp(r'[;\s]+')))
      if (one.split('=') case [final place] || [_, final place]
          when !one.contains('=') || one.toLowerCase().startsWith('${address.scheme}='))
        if (Uri.tryParse(place.contains('://') ? place : 'http://$place') case final proxy?
            when proxy.host.isNotEmpty && proxy.scheme.startsWith('http'))
          'PROXY ${proxy.hasPort ? proxy.authority : '${proxy.authority}:${proxy.port}'}',
  ];
  return ways.isEmpty ? 'DIRECT' : ways.join('; ');
}

bool _isPast(String bypass, Uri address) {
  final host = address.host.toLowerCase();
  if (host == 'localhost' || (InternetAddress.tryParse(host)?.isLoopback ?? false)) return true;
  return bypass.toLowerCase().split(RegExp(r'[;,\s]+')).where((one) => one.isNotEmpty).any((one) {
    if (one == '<local>') return !host.contains('.');
    final pattern = RegExp('^${RegExp.escape(one.split('://').last).replaceAll(r'\*', '.*')}\$');
    return pattern.hasMatch(host) || pattern.hasMatch('$host:${address.port}');
  });
}

/// WINHTTP_CURRENT_USER_IE_PROXY_CONFIG
final class _Set extends Struct {
  @Int32()
  external int detects;
  external Pointer<Utf16> script, proxies, bypass;
}

/// WINHTTP_AUTOPROXY_OPTIONS
final class _Question extends Struct {
  @Uint32()
  external int flags, detectFlags;
  external Pointer<Utf16> script;
  external Pointer<Void> reserved;
  @Uint32()
  external int reservedToo;
  @Int32()
  external int logsOn;
}

/// WINHTTP_PROXY_INFO
final class _Answer extends Struct {
  @Uint32()
  external int access;
  external Pointer<Utf16> proxies, bypass;
}

/// In the order of Windows: what the network announces, the script that is set, the proxy that is set.
String _ofWindows(Uri address) => using((arena) {
  if (_isPast('', address)) return 'DIRECT';
  final http = DynamicLibrary.open('winhttp.dll');
  final read = http.lookupFunction<Int32 Function(Pointer<_Set>), int Function(Pointer<_Set>)>(
    'WinHttpGetIEProxyConfigForCurrentUser',
  );
  final open = http
      .lookupFunction<
        Pointer<Void> Function(Pointer<Utf16>, Uint32, Pointer<Utf16>, Pointer<Utf16>, Uint32),
        Pointer<Void> Function(Pointer<Utf16>, int, Pointer<Utf16>, Pointer<Utf16>, int)
      >('WinHttpOpen');
  final ask = http
      .lookupFunction<
        Int32 Function(Pointer<Void>, Pointer<Utf16>, Pointer<_Question>, Pointer<_Answer>),
        int Function(Pointer<Void>, Pointer<Utf16>, Pointer<_Question>, Pointer<_Answer>)
      >('WinHttpGetProxyForUrl');
  final close = http.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('WinHttpCloseHandle');
  final free = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<Pointer<Void> Function(Pointer<Void>), Pointer<Void> Function(Pointer<Void>)>('GlobalFree');
  String taken(Pointer<Utf16> text) {
    if (text == nullptr) return '';
    final string = text.toDartString();
    free(text.cast());
    return string;
  }

  final all = arena<_Set>();
  if (read(all) == 0) return 'DIRECT';
  final script = taken(all.ref.script), proxies = taken(all.ref.proxies), bypass = taken(all.ref.bypass);
  if (all.ref.detects != 0 || script.isNotEmpty) {
    final session = open('RIFE Kit'.toNativeUtf16(allocator: arena), 1, nullptr, nullptr, 0); // itself without a proxy
    try {
      final question = arena<_Question>(), answer = arena<_Answer>();
      bool answers() => ask(session, '$address'.toNativeUtf16(allocator: arena), question, answer) != 0;
      question.ref
        ..flags =
            1 // WINHTTP_AUTOPROXY_AUTO_DETECT, by DHCP and DNS
        ..detectFlags = 3;
      var known = all.ref.detects != 0 && answers();
      if (!known && script.isNotEmpty) {
        question.ref
          ..flags =
              2 // WINHTTP_AUTOPROXY_CONFIG_URL
          ..detectFlags = 0
          ..script = script.toNativeUtf16(allocator: arena);
        known = answers();
      }
      if (known) return proxyIn(taken(answer.ref.proxies), taken(answer.ref.bypass), address);
    } finally {
      close(session);
    }
  }
  return proxyIn(proxies, bypass, address);
});
