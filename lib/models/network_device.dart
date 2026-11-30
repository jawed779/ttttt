/// Well-known management ports probed during LAN discovery.
const Map<int, String> kPortLabels = {
  22: 'SSH',
  23: 'Telnet',
  53: 'DNS',
  80: 'HTTP',
  443: 'HTTPS',
  8080: 'HTTP-alt',
  8443: 'HTTPS-alt',
  8291: 'Winbox',
  8728: 'RouterOS API',
  8729: 'RouterOS API-SSL',
};

class NetworkDevice {
  const NetworkDevice({required this.ip, required this.openPorts});

  final String ip;
  final List<int> openPorts;

  int get lastOctet => int.tryParse(ip.split('.').last) ?? 0;

  String get likelyType {
    if (openPorts.contains(8291) || openPorts.contains(8728) || openPorts.contains(8729)) {
      return 'احتمالاً MikroTik';
    }
    if (openPorts.contains(80) || openPorts.contains(443) || openPorts.contains(22) || openPorts.contains(8080)) {
      return 'دستگاه مدیریتی (روتر / AP / سوییچ)';
    }
    if (openPorts.isEmpty) return 'میزبان فعال (پورت‌های بررسی‌شده بسته)';
    return 'دستگاه شبکه';
  }

  String get portSummary => openPorts.isEmpty
      ? '—'
      : openPorts.map((p) => kPortLabels[p] == null ? '$p' : '$p (${kPortLabels[p]})').join('، ');
}
