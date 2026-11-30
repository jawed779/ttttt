import 'routeros_api.dart';

class IpConflict {
  const IpConflict(this.ip, this.reason);
  final String ip;
  final String reason;
}

/// Correlates the router's ARP table with its DHCP leases to flag *possible*
/// duplicate IPs. This is indicative only: a definitive answer also needs the
/// switch MAC address table.
List<IpConflict> analyzeIpConflicts({required List<ApiRow> arp, required List<ApiRow> leases}) {
  String norm(String? mac) => (mac ?? '').toUpperCase();
  final out = <IpConflict>[];

  final arpByIp = <String, Set<String>>{};
  for (final r in arp) {
    final ip = r['address'];
    final mac = norm(r['mac-address']);
    if (ip == null || ip.isEmpty || mac.isEmpty) continue;
    if (r['status'] == 'failed') continue;
    arpByIp.putIfAbsent(ip, () => <String>{}).add(mac);
  }

  final leasesByIp = <String, Set<String>>{};
  for (final r in leases) {
    final ip = r['address'];
    final mac = norm(r['mac-address']);
    if (ip == null || ip.isEmpty || mac.isEmpty) continue;
    final status = r['status'];
    if (status != null && status != 'bound') continue; // ignore waiting/offered leases
    leasesByIp.putIfAbsent(ip, () => <String>{}).add(mac);
  }

  leasesByIp.forEach((ip, macs) {
    if (macs.length > 1) {
      out.add(IpConflict(ip, 'چند Lease با MAC متفاوت: ${macs.join('، ')}'));
    }
    final arpMacs = arpByIp[ip];
    if (arpMacs != null && !arpMacs.any(macs.contains)) {
      out.add(IpConflict(
          ip, 'MAC در ARP (${arpMacs.join('، ')}) با MAC در Lease (${macs.join('، ')}) فرق دارد؛ احتمال IP تکراری یا IP ثابت دستی.'));
    }
  });

  arpByIp.forEach((ip, macs) {
    if (macs.length > 1) {
      out.add(IpConflict(ip, 'چند MAC در جدول ARP برای یک IP: ${macs.join('، ')}'));
    }
  });

  out.sort((a, b) => a.ip.compareTo(b.ip));
  return out;
}
