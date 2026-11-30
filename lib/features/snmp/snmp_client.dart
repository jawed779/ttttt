import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Read-only SNMP v1/v2c GETNEXT walker for authorised LAN devices.
///
/// Each [walk] uses its own UDP socket with a single listener (listening to a
/// RawDatagramSocket twice throws), retries lost packets, and ignores replies
/// whose request-id does not match.
class SnmpClient {
  SnmpClient({
    required this.host,
    this.community = 'public',
    this.port = 161,
    this.version = 1, // 0 = SNMPv1, 1 = SNMPv2c
    this.timeout = const Duration(seconds: 2),
    this.retries = 1,
  }) : assert(version == 0 || version == 1);

  final String host, community;
  final int port, version, retries;
  final Duration timeout;
  int _requestId = DateTime.now().microsecondsSinceEpoch & 0x7fffffff;

  Future<Map<String, String>> walk(String baseOid, {int maxRows = 2000}) async {
    final addresses = await InternetAddress.lookup(host);
    if (addresses.isEmpty) throw SocketException('Host not resolved: $host');
    final address = addresses.first;
    final socket = await RawDatagramSocket.bind(
      address.type == InternetAddressType.IPv6 ? InternetAddress.anyIPv6 : InternetAddress.anyIPv4,
      0,
    );
    final inbox = <List<int>>[];
    Completer<void>? waiter;
    final sub = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      Datagram? d = socket.receive();
      while (d != null) {
        inbox.add(d.data);
        d = socket.receive();
      }
      final w = waiter;
      if (w != null && !w.isCompleted) w.complete();
    });

    Future<List<int>?> nextPacket(Duration wait) async {
      final deadline = DateTime.now().add(wait);
      while (inbox.isEmpty) {
        final remaining = deadline.difference(DateTime.now());
        if (remaining <= Duration.zero) return null;
        final c = Completer<void>();
        waiter = c;
        await c.future.timeout(remaining, onTimeout: () {});
        waiter = null;
      }
      return inbox.removeAt(0);
    }

    final output = <String, String>{};
    var cursor = baseOid;
    try {
      for (var i = 0; i < maxRows; i++) {
        _SnmpResponse? resp;
        for (var attempt = 0; attempt <= retries && resp == null; attempt++) {
          final id = ++_requestId & 0x7fffffff;
          socket.send(_request(cursor, id), address, port);
          final deadline = DateTime.now().add(timeout);
          while (resp == null) {
            final packet = await nextPacket(deadline.difference(DateTime.now()));
            if (packet == null) break;
            _SnmpResponse parsed;
            try {
              parsed = _parse(packet);
            } on FormatException {
              continue;
            }
            if (parsed.id == id) resp = parsed;
          }
        }
        if (resp == null) throw TimeoutException('SNMP agent did not respond');
        if (resp.errorStatus == 2) break; // noSuchName: end of MIB in v1
        if (resp.errorStatus != 0) throw StateError('SNMP agent error: ${resp.errorStatus}');
        if (resp.bindings.isEmpty) break;
        final b = resp.bindings.first;
        final ended = b.type == 0x80 || b.type == 0x81 || b.type == 0x82; // noSuchObject/Instance/endOfMibView
        if (ended || !b.oid.startsWith('$baseOid.') || b.oid == cursor) break;
        output[b.oid] = b.value;
        cursor = b.oid;
      }
      return output;
    } finally {
      await sub.cancel();
      socket.close();
    }
  }

  List<int> _request(String oid, int id) {
    final varbind = _tlv(0x30, [..._oid(oid), ..._tlv(0x05, const [])]);
    final pdu = _tlv(0xa1, [..._integer(id), ..._integer(0), ..._integer(0), ..._tlv(0x30, varbind)]);
    return _tlv(0x30, [..._integer(version), ..._tlv(0x04, utf8.encode(community)), ...pdu]);
  }

  _SnmpResponse _parse(List<int> data) {
    try {
      final root = _read(data, 0);
      final msg = _children(data, root.start, root.end);
      if (msg.length < 3) throw const FormatException('Invalid SNMP message');
      final pdu = _children(data, msg[2].start, msg[2].end);
      if (pdu.length < 4) throw const FormatException('Invalid SNMP response PDU');
      final id = _int(data, pdu[0]);
      final error = _int(data, pdu[1]);
      final bindings = <_Binding>[];
      for (final vb in _children(data, pdu[3].start, pdu[3].end)) {
        final parts = _children(data, vb.start, vb.end);
        if (parts.length < 2) continue;
        final oid = _decodeOid(data.sublist(parts[0].start, parts[0].end));
        bindings.add(_Binding(oid, parts[1].tag, _value(data, parts[1], oid)));
      }
      return _SnmpResponse(id, error, bindings);
    } on RangeError {
      throw const FormatException('Truncated SNMP packet');
    }
  }

  static String _value(List<int> b, _Tlv t, String oid) {
    final v = b.sublist(t.start, t.end);
    String hex(List<int> bytes) => bytes.map((x) => x.toRadixString(16).padLeft(2, '0')).join(':');
    if (t.tag == 0x04) {
      if (oid.startsWith('1.3.6.1.2.1.17.4.3.1.1.')) return hex(v); // dot1dTpFdbAddress
      return utf8.decode(v, allowMalformed: true);
    }
    if (t.tag == 0x40) return v.join('.');
    if (t.tag == 0x06) return _decodeOid(v);
    if (t.tag == 0x05) return 'NULL';
    if (t.tag == 0x02 || (t.tag >= 0x41 && t.tag <= 0x46)) {
      var n = 0;
      for (final x in v) {
        n = (n << 8) | x;
      }
      return n.toString();
    }
    return hex(v);
  }

  static int _int(List<int> b, _Tlv t) {
    var n = 0;
    for (final x in b.sublist(t.start, t.end)) {
      n = (n << 8) | x;
    }
    return n;
  }

  static List<int> _integer(int n) {
    final a = <int>[];
    var x = n;
    do {
      a.insert(0, x & 255);
      x >>= 8;
    } while (x > 0);
    if ((a.first & 128) != 0) a.insert(0, 0);
    return _tlv(2, a);
  }

  static List<int> _tlv(int tag, List<int> v) => [tag, ..._length(v.length), ...v];

  static List<int> _length(int n) {
    if (n < 128) return [n];
    final a = <int>[];
    var x = n;
    while (x > 0) {
      a.insert(0, x & 255);
      x >>= 8;
    }
    return [128 | a.length, ...a];
  }

  static List<int> _oid(String s) {
    final p = s.split('.').map(int.parse).toList();
    if (p.length < 2) throw const FormatException('Invalid OID');
    final a = <int>[p[0] * 40 + p[1]];
    for (final part in p.skip(2)) {
      var n = part;
      final q = <int>[n & 127];
      n >>= 7;
      while (n > 0) {
        q.insert(0, 128 | (n & 127));
        n >>= 7;
      }
      a.addAll(q);
    }
    return _tlv(6, a);
  }

  static String _decodeOid(List<int> b) {
    if (b.isEmpty) return '';
    final a = <int>[b[0] ~/ 40, b[0] % 40];
    var n = 0;
    for (final x in b.skip(1)) {
      n = (n << 7) | (x & 127);
      if ((x & 128) == 0) {
        a.add(n);
        n = 0;
      }
    }
    return a.join('.');
  }

  static _Tlv _read(List<int> b, int p) {
    final tag = b[p++];
    var len = b[p++];
    if ((len & 128) != 0) {
      final count = len & 127;
      len = 0;
      for (var i = 0; i < count; i++) {
        len = (len << 8) | b[p++];
      }
    }
    return _Tlv(tag, p, p + len);
  }

  static List<_Tlv> _children(List<int> b, int p, int end) {
    final a = <_Tlv>[];
    while (p < end) {
      final t = _read(b, p);
      a.add(t);
      p = t.end;
    }
    return a;
  }
}

class _Tlv {
  const _Tlv(this.tag, this.start, this.end);
  final int tag, start, end;
}

class _Binding {
  const _Binding(this.oid, this.type, this.value);
  final String oid, value;
  final int type;
}

class _SnmpResponse {
  const _SnmpResponse(this.id, this.errorStatus, this.bindings);
  final int id, errorStatus;
  final List<_Binding> bindings;
}
