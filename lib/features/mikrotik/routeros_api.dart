import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// One RouterOS API reply row (`!re`), e.g. {'.id': '*1', 'name': 'ether1'}.
typedef ApiRow = Map<String, String>;

/// Error reported by RouterOS (`!trap`/`!fatal`) or by this client.
class RouterOsException implements Exception {
  const RouterOsException(this.message);
  final String message;
  @override
  String toString() => message;
}

class BulkResult {
  const BulkResult(this.removed, this.failed, this.lastError);
  final int removed;
  final int failed;
  final String? lastError;
}

/// Minimal RouterOS API client (RouterOS >= 6.43 plain-text login).
/// API port 8728 (plain) / 8729 (TLS).
///
/// Commands are serialised through an internal queue so that two UI actions can
/// never interleave on the same socket, and every reply is read up to `!done`
/// (even after a `!trap`) so the stream never loses synchronisation.
class RouterOsApi {
  RouterOsApi({
    required this.host,
    required this.username,
    required this.password,
    this.port = 8729,
    this.useTls = true,
    this.allowSelfSigned = false,
    this.timeout = const Duration(seconds: 10),
  });

  final String host, username, password;
  final int port;
  final bool useTls;
  final bool allowSelfSigned;
  final Duration timeout;

  Socket? _socket;
  _ApiByteReader? _reader;
  Future<void> _queue = Future<void>.value();

  bool get isConnected => _socket != null;

  Future<void> connect() async {
    await close();
    try {
      final Socket socket = useTls
          ? await SecureSocket.connect(
              host,
              port,
              timeout: timeout,
              onBadCertificate: allowSelfSigned ? (X509Certificate _) => true : null,
            )
          : await Socket.connect(host, port, timeout: timeout);
      _socket = socket;
      _reader = _ApiByteReader(socket);
      await command(['/login', '=name=$username', '=password=$password']);
    } catch (e) {
      await close();
      rethrow;
    }
  }

  /// Runs one API command and returns all `!re` rows.
  /// Throws [RouterOsException] if RouterOS answered with `!trap`.
  Future<List<ApiRow>> command(List<String> words) {
    final done = Completer<List<ApiRow>>();
    _queue = _queue.then((_) async {
      try {
        done.complete(await _execute(words));
      } catch (e, st) {
        // Protocol-level errors (!trap) leave the stream in sync; anything else
        // (timeout, closed socket) means the connection is unusable.
        if (e is! RouterOsException) await close();
        done.completeError(e, st);
      }
    });
    return done.future;
  }

  Future<List<ApiRow>> _execute(List<String> words) async {
    final socket = _socket;
    final reader = _reader;
    if (socket == null || reader == null) {
      throw const RouterOsException('ابتدا به روتر وصل شوید');
    }
    final bytes = <int>[];
    for (final word in words) {
      final encoded = utf8.encode(word);
      bytes.addAll(_encodeLength(encoded.length));
      bytes.addAll(encoded);
    }
    bytes.add(0);
    socket.add(bytes);
    await socket.flush();

    final rows = <ApiRow>[];
    String? trap;
    while (true) {
      final pending = reader.readSentence();
      pending.ignore();
      final sentence = await pending.timeout(timeout);
      if (sentence.isEmpty) continue;
      final type = sentence.first;
      if (type == '!re') {
        rows.add(_attributes(sentence));
      } else if (type == '!trap') {
        trap = _attributes(sentence)['message'] ?? 'RouterOS error';
      } else if (type == '!fatal') {
        throw RouterOsException(sentence.length > 1 ? sentence[1] : 'RouterOS fatal error');
      } else if (type == '!done') {
        break;
      }
    }
    if (trap != null) throw RouterOsException(trap);
    return rows;
  }

  ApiRow _attributes(List<String> sentence) {
    final map = <String, String>{};
    for (final word in sentence.skip(1)) {
      if (!word.startsWith('=')) continue;
      final i = word.indexOf('=', 1);
      if (i < 0) {
        map[word.substring(1)] = '';
      } else {
        map[word.substring(1, i)] = word.substring(i + 1);
      }
    }
    return map;
  }

  Future<List<ApiRow>> _list(String path, String proplist) =>
      command([path, '=.proplist=$proplist']);

  Future<List<ApiRow>> getResources() => _list('/system/resource/print',
      'uptime,version,board-name,architecture-name,cpu-load,free-memory,total-memory');

  Future<List<ApiRow>> getInterfaces() => _list('/interface/print',
      '.id,name,type,running,disabled,mac-address,comment,link-downs');

  /// Negotiated link state/rate for the given ethernet interfaces.
  Future<Map<String, ApiRow>> getEthernetMonitor(List<String> names) async {
    if (names.isEmpty) return {};
    final rows = await command(['/interface/ethernet/monitor', '=numbers=${names.join(',')}', '=once=']);
    return {for (final r in rows) if (r['name'] != null) r['name']!: r};
  }

  Future<List<ApiRow>> getDhcpServers() => _list('/ip/dhcp-server/print',
      '.id,name,interface,address-pool,lease-time,authoritative,disabled,invalid,dynamic');

  /// Enable or disable one DHCP server instance (can interrupt client leases).
  Future<void> setDhcpServerEnabled(String id, {required bool enabled}) async {
    if (id.isEmpty) throw const RouterOsException('شناسه DHCP Server خالی است');
    await command(['/ip/dhcp-server/set', '=.id=$id', '=disabled=${enabled ? 'no' : 'yes'}']);
  }

  Future<List<ApiRow>> getRoutes() => _list('/ip/route/print',
      '.id,dst-address,gateway,distance,comment,dynamic,active,disabled');

  Future<List<ApiRow>> getPppActive() => _list('/ppp/active/print',
      '.id,name,service,caller-id,address,uptime,encoding');

  Future<List<ApiRow>> getHotspotActive() => _list('/ip/hotspot/active/print',
      '.id,user,address,mac-address,server,uptime,bytes-in,bytes-out');

  Future<void> disconnectPpp(String id) => _removeById('/ppp/active/remove', id);
  Future<void> disconnectHotspot(String id) => _removeById('/ip/hotspot/active/remove', id);

  Future<void> _removeById(String path, String id) async {
    if (id.isEmpty) throw const RouterOsException('شناسه نشست خالی است');
    await command([path, '=.id=$id']);
  }

  /// Disconnects every active PPP and/or Hotspot session. The caller must obtain
  /// explicit operator confirmation first. One failing session does not stop the rest.
  Future<BulkResult> disconnectAllSubscribers({bool ppp = true, bool hotspot = true}) async {
    var removed = 0;
    var failed = 0;
    String? lastError;
    Future<void> sweep(List<ApiRow> sessions, Future<void> Function(String) remove) async {
      for (final s in sessions) {
        final id = s['.id'];
        if (id == null || id.isEmpty) continue;
        try {
          await remove(id);
          removed++;
        } on RouterOsException catch (e) {
          failed++;
          lastError = e.message;
        }
      }
    }

    if (ppp) await sweep(await getPppActive(), disconnectPpp);
    if (hotspot) await sweep(await getHotspotActive(), disconnectHotspot);
    return BulkResult(removed, failed, lastError);
  }

  Future<List<ApiRow>> getArpTable() =>
      _list('/ip/arp/print', '.id,address,mac-address,interface,status,dynamic');

  Future<List<ApiRow>> getDhcpLeases() => _list('/ip/dhcp-server/lease/print',
      '.id,address,mac-address,host-name,server,status,expires-after,dynamic,blocked');

  Future<List<ApiRow>> getDhcpAlerts() =>
      _list('/ip/dhcp-server/alert/print', '.id,interface,alert-timeout,disabled');

  /// Enables RouterOS DHCP Alert (rogue DHCP *detection*) on an interface.
  Future<void> addDhcpAlert(String interface) async {
    if (interface.trim().isEmpty) throw const RouterOsException('اینترفیس انتخاب نشده است');
    final existing = await getDhcpAlerts();
    if (existing.any((r) => r['interface'] == interface && r['disabled'] != 'true')) return;
    await command(['/ip/dhcp-server/alert/add', '=interface=$interface', '=alert-timeout=1m']);
  }

  Future<void> reboot() async {
    try {
      await command(['/system/reboot']);
    } on SocketException {
      // The router closes the connection while rebooting: expected.
    } on TimeoutException {
      // Same: no reply is sent while shutting down.
    }
  }

  /// Changes the password of [user] (looked up by name; `*current` is not a valid API id).
  Future<void> changePassword(String user, String newPassword) async {
    if (newPassword.length < 12) {
      throw const RouterOsException('رمز جدید باید حداقل ۱۲ حرف داشته باشد');
    }
    final rows = await command(['/user/print', '=.proplist=.id,name', '?name=$user']);
    final id = rows.isEmpty ? null : rows.first['.id'];
    if (id == null) throw RouterOsException('کاربر «$user» روی روتر پیدا نشد');
    await command(['/user/set', '=.id=$id', '=password=$newPassword']);
  }

  Future<void> close() async {
    final socket = _socket;
    _socket = null;
    _reader = null;
    socket?.destroy();
  }

  List<int> _encodeLength(int n) {
    if (n < 0x80) return [n];
    if (n < 0x4000) return [(n >> 8) | 0x80, n & 0xff];
    if (n < 0x200000) return [(n >> 16) | 0xc0, (n >> 8) & 0xff, n & 0xff];
    if (n < 0x10000000) return [(n >> 24) | 0xe0, (n >> 16) & 0xff, (n >> 8) & 0xff, n & 0xff];
    return [0xf0, (n >> 24) & 0xff, (n >> 16) & 0xff, (n >> 8) & 0xff, n & 0xff];
  }
}

/// Reads RouterOS API length-prefixed words across arbitrary TCP packet boundaries.
class _ApiByteReader {
  _ApiByteReader(Socket socket) : _iterator = StreamIterator<List<int>>(socket);
  final StreamIterator<List<int>> _iterator;
  List<int> _chunk = const [];
  int _offset = 0;

  Future<void> _fill() async {
    if (!await _iterator.moveNext()) {
      throw const SocketException('Router closed the connection');
    }
    _chunk = _iterator.current;
    _offset = 0;
  }

  Future<int> _byte() async {
    while (_offset >= _chunk.length) {
      await _fill();
    }
    return _chunk[_offset++];
  }

  Future<List<int>> _take(int n) async {
    final out = <int>[];
    while (out.length < n) {
      if (_offset >= _chunk.length) await _fill();
      final available = _chunk.length - _offset;
      final need = n - out.length;
      final k = available < need ? available : need;
      out.addAll(_chunk.sublist(_offset, _offset + k));
      _offset += k;
    }
    return out;
  }

  Future<int> _length() async {
    final c = await _byte();
    if ((c & 0x80) == 0) return c;
    if ((c & 0xc0) == 0x80) return ((c & 0x3f) << 8) | await _byte();
    if ((c & 0xe0) == 0xc0) {
      final b1 = await _byte();
      final b2 = await _byte();
      return ((c & 0x1f) << 16) | (b1 << 8) | b2;
    }
    if ((c & 0xf0) == 0xe0) {
      final b1 = await _byte();
      final b2 = await _byte();
      final b3 = await _byte();
      return ((c & 0x0f) << 24) | (b1 << 16) | (b2 << 8) | b3;
    }
    if (c == 0xf0) {
      final b1 = await _byte();
      final b2 = await _byte();
      final b3 = await _byte();
      final b4 = await _byte();
      return (b1 << 24) | (b2 << 16) | (b3 << 8) | b4;
    }
    throw const FormatException('Invalid RouterOS API length');
  }

  Future<List<String>> readSentence() async {
    final words = <String>[];
    while (true) {
      final length = await _length();
      if (length == 0) return words;
      if (length > 16 * 1024 * 1024) throw const FormatException('RouterOS word too large');
      words.add(utf8.decode(await _take(length), allowMalformed: true));
    }
  }
}
