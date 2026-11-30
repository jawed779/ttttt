import 'dart:async';
import 'dart:io';
import 'dart:math';

class DhcpOffer {
  const DhcpOffer({
    required this.serverId,
    required this.source,
    required this.offeredIp,
    this.mask,
    this.router,
    this.domain,
    this.dns = const [],
    this.leaseSeconds,
  });
  final String serverId, source, offeredIp;
  final String? mask, router, domain;
  final List<String> dns;
  final int? leaseSeconds;
}

/// Active DHCP server discovery: broadcasts one DHCPDISCOVER (random locally
/// administered MAC, so no real lease is taken: no REQUEST is ever sent) and
/// collects every DHCPOFFER. Every distinct responder is a DHCP server on the
/// segment, so an unexpected one is a rogue server.
///
/// Needs to bind UDP port 68: works on Windows/Linux/macOS desktops (Linux
/// needs root); normal, non-rooted Android refuses to bind it.
class DhcpProbe {
  static List<int> buildDiscover(int xid, List<int> mac) {
    final d = List<int>.filled(300, 0);
    d[0] = 1; // BOOTREQUEST
    d[1] = 1; // Ethernet
    d[2] = 6; // MAC length
    d[4] = (xid >> 24) & 255;
    d[5] = (xid >> 16) & 255;
    d[6] = (xid >> 8) & 255;
    d[7] = xid & 255;
    d[10] = 0x80; // broadcast flag: offers are broadcast back to us
    for (var i = 0; i < 6; i++) {
      d[28 + i] = mac[i];
    }
    d[236] = 99;
    d[237] = 130;
    d[238] = 83;
    d[239] = 99;
    const options = [53, 1, 1, 55, 6, 1, 3, 6, 15, 51, 54, 255];
    for (var i = 0; i < options.length; i++) {
      d[240 + i] = options[i];
    }
    return d;
  }

  static String _ip(List<int> b) => b.join('.');

  static DhcpOffer? parseOffer(List<int> data, int xid, String source) {
    if (data.length < 241 || data[0] != 2) return null;
    final id = (data[4] << 24) | (data[5] << 16) | (data[6] << 8) | data[7];
    if (id != xid) return null;
    if (data[236] != 99 || data[237] != 130 || data[238] != 83 || data[239] != 99) return null;
    final offered = _ip(data.sublist(16, 20));
    int? type;
    String? serverId, mask, router, domain;
    int? lease;
    final dns = <String>[];
    var i = 240;
    while (i < data.length) {
      final code = data[i];
      if (code == 255) break;
      if (code == 0) {
        i++;
        continue;
      }
      if (i + 1 >= data.length) break;
      final len = data[i + 1];
      if (i + 2 + len > data.length) break;
      final v = data.sublist(i + 2, i + 2 + len);
      switch (code) {
        case 53:
          if (v.isNotEmpty) type = v[0];
        case 54:
          if (v.length == 4) serverId = _ip(v);
        case 1:
          if (v.length == 4) mask = _ip(v);
        case 3:
          if (v.length >= 4) router = _ip(v.sublist(0, 4));
        case 6:
          for (var k = 0; k + 4 <= v.length; k += 4) {
            dns.add(_ip(v.sublist(k, k + 4)));
          }
        case 15:
          domain = String.fromCharCodes(v);
        case 51:
          if (v.length == 4) lease = (v[0] << 24) | (v[1] << 16) | (v[2] << 8) | v[3];
      }
      i += 2 + len;
    }
    if (type != 2) return null; // not a DHCPOFFER
    return DhcpOffer(
      serverId: serverId ?? source,
      source: source,
      offeredIp: offered,
      mask: mask,
      router: router,
      domain: domain,
      dns: dns,
      leaseSeconds: lease,
    );
  }

  Future<List<DhcpOffer>> discover({String? localIp, Duration listen = const Duration(seconds: 6)}) async {
    final bindAddress = (localIp == null || localIp.isEmpty) ? InternetAddress.anyIPv4 : InternetAddress(localIp);
    final socket = await RawDatagramSocket.bind(bindAddress, 68, reuseAddress: true);
    socket.broadcastEnabled = true;
    final rnd = Random.secure();
    final xid = rnd.nextInt(0x7fffffff);
    final mac = <int>[0x02, ...List<int>.generate(5, (_) => rnd.nextInt(256))];
    final offers = <String, DhcpOffer>{};
    final sub = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      Datagram? d = socket.receive();
      while (d != null) {
        final offer = parseOffer(d.data, xid, d.address.address);
        if (offer != null) offers[d.address.address] = offer;
        d = socket.receive();
      }
    });
    try {
      final packet = buildDiscover(xid, mac);
      final target = InternetAddress('255.255.255.255');
      socket.send(packet, target, 67);
      await Future<void>.delayed(listen ~/ 2);
      socket.send(packet, target, 67); // one retry: UDP may be lost
      await Future<void>.delayed(listen - (listen ~/ 2));
    } finally {
      await sub.cancel();
      socket.close();
    }
    return offers.values.toList();
  }
}
