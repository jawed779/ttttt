/// Pure IPv4 subnet maths (no I/O) used by the Subnet Calculator tool.
class SubnetInfo {
  const SubnetInfo({
    required this.address,
    required this.prefix,
    required this.network,
    required this.broadcast,
    required this.mask,
  });

  final int address, prefix, network, broadcast, mask;

  static const _all = 0xFFFFFFFF;

  static int? parseIp(String s) {
    final parts = s.trim().split('.');
    if (parts.length != 4) return null;
    var value = 0;
    for (final p in parts) {
      final n = int.tryParse(p);
      if (n == null || n < 0 || n > 255) return null;
      value = (value << 8) | n;
    }
    return value;
  }

  static String format(int v) =>
      '${(v >> 24) & 255}.${(v >> 16) & 255}.${(v >> 8) & 255}.${v & 255}';

  /// Accepts `192.168.1.10/24` or `192.168.1.10 255.255.255.0`.
  static SubnetInfo? parse(String input) {
    final text = input.trim();
    int? ip;
    int? prefix;
    if (text.contains('/')) {
      final parts = text.split('/');
      if (parts.length != 2) return null;
      ip = parseIp(parts[0]);
      prefix = int.tryParse(parts[1].trim());
    } else {
      final parts = text.split(RegExp(r'\s+'));
      if (parts.length != 2) return null;
      ip = parseIp(parts[0]);
      final m = parseIp(parts[1]);
      if (m != null) {
        // A valid mask is contiguous ones followed by zeros.
        final inv = (~m) & _all;
        if ((inv & (inv + 1)) != 0) return null;
        prefix = 32 - inv.toRadixString(2).replaceAll('0', '').length;
        if (inv == 0) prefix = 32;
      }
    }
    if (ip == null || prefix == null || prefix < 0 || prefix > 32) return null;
    final mask = prefix == 0 ? 0 : (_all << (32 - prefix)) & _all;
    final network = ip & mask;
    final broadcast = network | ((~mask) & _all);
    return SubnetInfo(address: ip, prefix: prefix, network: network, broadcast: broadcast, mask: mask);
  }

  int get totalAddresses => 1 << (32 - prefix);

  int get usableHosts {
    if (prefix == 32) return 1;
    if (prefix == 31) return 2;
    return totalAddresses - 2;
  }

  int get firstHost => (prefix >= 31) ? network : network + 1;
  int get lastHost => (prefix >= 31) ? broadcast : broadcast - 1;
  int get wildcard => (~mask) & _all;
}
