import 'dart:async';
import 'dart:io';

import '../../models/network_device.dart';

class _Probe {
  final List<int> open = [];
  bool refused = false;
  bool get alive => open.isNotEmpty || refused;
}

/// TCP-based LAN discovery.
///
/// A host is reported when at least one probed port accepts the connection, or
/// when it actively refuses one (a TCP RST proves the host is alive even if all
/// probed ports are closed). Hosts that silently drop packets are not seen.
class LanScanner {
  bool _cancelled = false;

  void cancel() => _cancelled = true;

  Future<List<NetworkDevice>> scanSubnet(
    String subnet, {
    int firstHost = 1,
    int lastHost = 254,
    int concurrency = 24,
    Duration timeout = const Duration(milliseconds: 600),
    void Function(int completed, int total)? onProgress,
  }) async {
    _cancelled = false;
    final results = <NetworkDevice>[];
    final total = lastHost - firstHost + 1;
    var completed = 0;
    var next = firstHost;

    Future<void> worker() async {
      while (!_cancelled) {
        final host = next++;
        if (host > lastHost) return;
        final ip = '$subnet.$host';
        final probe = await _probe(ip, timeout);
        completed++;
        onProgress?.call(completed, total);
        if (probe.alive) results.add(NetworkDevice(ip: ip, openPorts: probe.open));
      }
    }

    await Future.wait(List.generate(concurrency, (_) => worker()));
    results.sort((a, b) => a.lastOctet.compareTo(b.lastOctet));
    return results;
  }

  Future<_Probe> _probe(String host, Duration timeout) async {
    final probe = _Probe();
    await Future.wait(kPortLabels.keys.map((port) async {
      try {
        final socket = await Socket.connect(host, port, timeout: timeout);
        socket.destroy();
        probe.open.add(port);
      } on SocketException catch (e) {
        final code = e.osError?.errorCode;
        // ECONNREFUSED: Linux/Android 111, macOS 61, Windows 10061
        if (code == 111 || code == 61 || code == 10061) probe.refused = true;
      } catch (_) {
        // timeout / unreachable: host silent on this port
      }
    }));
    probe.open.sort();
    return probe;
  }
}
