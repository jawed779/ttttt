import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/widgets.dart';
import 'ip_conflicts.dart';
import 'routeros_api.dart';

class MikroTikPage extends StatefulWidget {
  const MikroTikPage({super.key});
  @override
  State<MikroTikPage> createState() => _MikroTikPageState();
}

class _MikroTikPageState extends State<MikroTikPage> {
  static const _vault = FlutterSecureStorage();

  final _host = TextEditingController(text: '192.168.88.1');
  final _port = TextEditingController(text: '8729');
  final _user = TextEditingController(text: 'admin');
  final _pass = TextEditingController();
  bool _tls = true;
  bool _selfSigned = false;
  bool _hasProfile = false;
  bool _busy = false;
  String _status = 'API-SSL را در روتر فعال و یک حساب با دسترسی محدود بسازید.';

  RouterOsApi? _api;
  List<ApiRow> _resources = [], _interfaces = [], _dhcp = [], _routes = [];
  List<ApiRow> _arp = [], _leases = [], _alerts = [], _ppp = [], _hotspot = [];

  bool get _connected => _api?.isConnected ?? false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _api?.close();
    _host.dispose();
    _port.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  // ───────────────────────── saved profile ─────────────────────────

  Future<void> _loadProfile() async {
    try {
      final h = await _vault.read(key: 'router_host');
      final u = await _vault.read(key: 'router_user');
      final p = await _vault.read(key: 'router_pass');
      if (h == null || u == null || p == null || !mounted) return;
      final port = await _vault.read(key: 'router_port');
      final tls = await _vault.read(key: 'router_tls');
      final self = await _vault.read(key: 'router_self_signed');
      setState(() {
        _host.text = h;
        _user.text = u;
        _pass.text = p;
        _tls = tls != 'false';
        _selfSigned = self == 'true';
        _port.text = port ?? (_tls ? '8729' : '8728');
        _hasProfile = true;
      });
    } catch (e) {
      if (mounted) setState(() => _status = 'خواندن پروفایل امن ناموفق: $e');
    }
  }

  Future<void> _saveProfile({bool silent = false}) async {
    if (_host.text.trim().isEmpty || _user.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _status = 'IP، نام کاربری و رمز را وارد کنید.');
      return;
    }
    try {
      await _vault.write(key: 'router_host', value: _host.text.trim());
      await _vault.write(key: 'router_user', value: _user.text.trim());
      await _vault.write(key: 'router_pass', value: _pass.text);
      await _vault.write(key: 'router_port', value: _port.text.trim());
      await _vault.write(key: 'router_tls', value: _tls.toString());
      await _vault.write(key: 'router_self_signed', value: _selfSigned.toString());
      if (!mounted) return;
      setState(() {
        _hasProfile = true;
        if (!silent) _status = 'پروفایل روتر به‌صورت امن (Android Keystore) ذخیره شد.';
      });
    } catch (e) {
      if (mounted) setState(() => _status = 'ذخیره پروفایل ناموفق: $e');
    }
  }

  Future<void> _deleteProfile() async {
    if (!await confirmDialog(context, 'پروفایل ذخیره‌شده از گوشی حذف شود؟')) return;
    try {
      for (final key in const ['router_host', 'router_user', 'router_pass', 'router_port', 'router_tls', 'router_self_signed']) {
        await _vault.delete(key: key); // not deleteAll(): it would also wipe AP passwords
      }
      if (mounted) setState(() {
        _hasProfile = false;
        _pass.clear();
        _status = 'پروفایل حذف شد.';
      });
    } catch (e) {
      if (mounted) setState(() => _status = 'حذف ناموفق: $e');
    }
  }

  // ───────────────────────── connection ─────────────────────────

  Future<RouterOsApi> _openApi() async {
    final host = _host.text.trim();
    final user = _user.text.trim();
    final port = int.tryParse(_port.text.trim());
    if (host.isEmpty || user.isEmpty || port == null || port < 1 || port > 65535) {
      throw const RouterOsException('IP، پورت و نام کاربری را درست وارد کنید.');
    }
    final api = RouterOsApi(
      host: host,
      username: user,
      password: _pass.text,
      port: port,
      useTls: _tls,
      allowSelfSigned: _selfSigned,
    );
    await api.connect();
    return api;
  }

  Future<RouterOsApi> _requireApi() async {
    final current = _api;
    if (current != null && current.isConnected) return current;
    final api = await _openApi();
    _api = api;
    return api;
  }

  Future<void> _closeApi() async {
    final api = _api;
    _api = null;
    await api?.close();
  }

  String _explain(Object e) {
    if (e is HandshakeException || e is TlsException) {
      return 'گواهی TLS روتر پذیرفته نشد. اگر روتر گواهی self-signed دارد، گزینه «پذیرش گواهی self-signed» را روشن کنید یا گواهی معتبر نصب کنید.';
    }
    if (e is TimeoutException) return 'روتر در زمان مقرر پاسخ نداد. IP، پورت و دسترسی شبکه را بررسی کنید.';
    if (e is SocketException) return 'ارتباط با روتر برقرار نشد: ${e.message}';
    return e.toString();
  }

  /// Runs [action] with busy/status handling; [action] returns the success message.
  Future<void> _run(String progress, Future<String?> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = progress;
    });
    try {
      final message = await action();
      if (mounted && message != null) setState(() => _status = message);
    } catch (e) {
      if (mounted) setState(() => _status = _explain(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<List<ApiRow>> _safe(List<String> failed, String label, Future<List<ApiRow>> Function() load) async {
    try {
      return await load();
    } on RouterOsException {
      failed.add(label); // e.g. package not installed / permission denied
      return const <ApiRow>[];
    }
  }

  /// Returns names of sections the router refused (optional packages/permissions).
  Future<List<String>> _refreshAll() async {
    final api = await _requireApi();
    final failed = <String>[];
    final resources = await _safe(failed, 'resource', api.getResources);
    var interfaces = await _safe(failed, 'interface', api.getInterfaces);
    final dhcp = await _safe(failed, 'dhcp-server', api.getDhcpServers);
    final routes = await _safe(failed, 'route', api.getRoutes);
    final arp = await _safe(failed, 'arp', api.getArpTable);
    final leases = await _safe(failed, 'dhcp-lease', api.getDhcpLeases);
    final alerts = await _safe(failed, 'dhcp-alert', api.getDhcpAlerts);
    final ppp = await _safe(failed, 'ppp', api.getPppActive);
    final hotspot = await _safe(failed, 'hotspot', api.getHotspotActive);

    final ethNames = interfaces
        .where((r) => r['type'] == 'ether' && r['disabled'] != 'true')
        .map((r) => r['name'])
        .whereType<String>()
        .toList();
    try {
      final rates = await api.getEthernetMonitor(ethNames);
      interfaces = interfaces.map((r) {
        final m = rates[r['name']];
        if (m == null) return r;
        return <String, String>{...r, 'link': m['status'] ?? '', 'rate': m['rate'] ?? ''};
      }).toList();
    } on RouterOsException {
      // link-rate monitoring unsupported on this RouterOS version/permission set
    }

    if (!mounted) return failed;
    setState(() {
      _resources = resources;
      _interfaces = interfaces;
      _dhcp = dhcp;
      _routes = routes;
      _arp = arp;
      _leases = leases;
      _alerts = alerts;
      _ppp = ppp;
      _hotspot = hotspot;
    });
    return failed;
  }

  String _refreshMessage(String prefix, List<String> failed) =>
      failed.isEmpty ? prefix : '$prefix (بخش‌های ناموجود/بدون دسترسی: ${failed.join('، ')})';

  Future<void> _connect() => _run('در حال اتصال…', () async {
        await _closeApi();
        _api = await _openApi();
        final failed = await _refreshAll();
        if (_hasProfile) await _saveProfile(silent: true);
        return _refreshMessage('اتصال موفق به روتر', failed);
      });

  Future<void> _refresh() => _run('در حال بروزرسانی…', () async {
        final failed = await _refreshAll();
        return _refreshMessage('بروزرسانی شد', failed);
      });

  // ───────────────────────── actions ─────────────────────────

  Future<void> _setDhcpServerState(ApiRow server, bool enabled) async {
    final id = server['.id'];
    if (id == null || id.isEmpty) {
      setState(() => _status = 'شناسه DHCP Server در پاسخ روتر نیست.');
      return;
    }
    final name = server['name'] ?? server['interface'] ?? id;
    final warn = enabled
        ? 'کلاینت‌ها می‌توانند از این سرور IP بگیرند.'
        : 'کلاینت‌های جدید ممکن است IP نگیرند و تمدید Lease مختل شود.';
    if (!await confirmDialog(context, 'DHCP Server «$name» ${enabled ? 'فعال' : 'غیرفعال'} شود؟ $warn')) return;
    await _run('در حال اعمال…', () async {
      final api = await _requireApi();
      await api.setDhcpServerEnabled(id, enabled: enabled);
      await _refreshAll();
      return 'وضعیت DHCP Server «$name» تغییر کرد.';
    });
  }

  Future<void> _enableDhcpAlert() async {
    final names = _interfaces.map((r) => r['name']).whereType<String>().where((n) => n.isNotEmpty).toList();
    if (names.isEmpty) {
      setState(() => _status = 'اینترفیسی برای انتخاب نیست؛ ابتدا بروزرسانی کنید.');
      return;
    }
    var selected = names.first;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('فعال‌سازی DHCP Alert'),
          content: DropdownButtonFormField<String>(
            value: selected,
            items: names.map((n) => DropdownMenuItem(value: n, child: Text(n))).toList(),
            onChanged: (v) {
              if (v != null) setLocal(() => selected = v);
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('لغو')),
            FilledButton(onPressed: () => Navigator.pop(ctx, selected), child: const Text('ادامه')),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (!await confirmDialog(context, 'DHCP Alert روی «$choice» فعال شود؟ تنظیمات روتر تغییر می‌کند و به دسترسی Write نیاز دارد. (فقط تشخیص DHCP غیرمجاز است، نه مسدودسازی)')) return;
    await _run('در حال اعمال…', () async {
      final api = await _requireApi();
      await api.addDhcpAlert(choice);
      await _refreshAll();
      return 'DHCP Alert برای «$choice» تنظیم شد.';
    });
  }

  Future<void> _disconnectOne(ApiRow row, {required bool ppp}) async {
    final id = row['.id'];
    if (id == null || id.isEmpty) return;
    final who = row['name'] ?? row['user'] ?? id;
    if (!await confirmDialog(context, 'اتصال «$who» قطع شود؟ ممکن است کاربر دوباره خودکار وصل شود.')) return;
    await _run('در حال قطع اتصال…', () async {
      final api = await _requireApi();
      if (ppp) {
        await api.disconnectPpp(id);
      } else {
        await api.disconnectHotspot(id);
      }
      await _refreshAll();
      return 'اتصال «$who» قطع شد.';
    });
  }

  Future<void> _disconnectSubscribers() async {
    await _run('در حال خواندن نشست‌های فعال…', () async {
      await _refreshAll();
      return null;
    });
    if (!mounted || !_connected) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('قطع اتصال کاربران'),
        content: Text('نشست‌های فعال: ${_ppp.length} کاربر PPP/PPPoE و ${_hotspot.length} کاربر Hotspot. کدام گروه قطع شود؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('لغو')),
          OutlinedButton(onPressed: () => Navigator.pop(ctx, 'hotspot'), child: const Text('فقط Hotspot')),
          OutlinedButton(onPressed: () => Navigator.pop(ctx, 'ppp'), child: const Text('فقط PPP')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'all'), child: const Text('همه')),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final count = choice == 'all' ? _ppp.length + _hotspot.length : (choice == 'ppp' ? _ppp.length : _hotspot.length);
    if (count == 0) {
      setState(() => _status = 'در گروه انتخاب‌شده نشست فعالی نیست.');
      return;
    }
    if (!await confirmDialog(context, 'اتصال $count نشست قطع می‌شود. کاربران ممکن است دوباره خودکار وصل شوند. مطمئن هستید؟')) return;
    await _run('در حال قطع اتصال…', () async {
      final api = await _requireApi();
      final r = await api.disconnectAllSubscribers(ppp: choice == 'all' || choice == 'ppp', hotspot: choice == 'all' || choice == 'hotspot');
      await _refreshAll();
      return r.failed == 0
          ? '${r.removed} نشست قطع شد.'
          : '${r.removed} نشست قطع شد، ${r.failed} ناموفق (${r.lastError ?? '-'}).';
    });
  }

  Future<void> _reboot() async {
    if (!await confirmDialog(context, 'روتر Restart شود؟ ارتباط همه کاربران قطع می‌شود.')) return;
    await _run('ارسال فرمان…', () async {
      final api = await _requireApi();
      await api.reboot();
      await _closeApi();
      return 'فرمان Reboot ارسال شد؛ چند دقیقه صبر کنید و دوباره وصل شوید.';
    });
  }

  Future<void> _changePassword() async {
    // Not disposed on purpose: disposing while the dialog's exit animation is
    // still running triggers "used after being disposed" errors.
    final controller = TextEditingController();
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('رمز جدید برای «${_user.text.trim()}»'),
        content: TextField(
          controller: controller,
          obscureText: true,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(hintText: 'حداقل ۱۲ حرف'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لغو')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تغییر')),
        ],
      ),
    );
    if (yes != true) return;
    final newPass = controller.text;
    await _run('در حال تغییر رمز…', () async {
      final api = await _requireApi();
      await api.changePassword(_user.text.trim(), newPass);
      if (mounted) setState(() => _pass.text = newPass);
      if (_hasProfile) await _saveProfile(silent: true);
      return 'رمز تغییر کرد.${_hasProfile ? ' پروفایل ذخیره‌شده هم بروز شد.' : ''}';
    });
  }

  // ───────────────────────── UI ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final conflicts = analyzeIpConflicts(arp: _arp, leases: _leases);
    return ListView(padding: const EdgeInsets.all(16), children: [
      const PageTitle('MikroTik RouterOS'),
      LtrTextField(controller: _host, label: 'IP روتر', hint: '192.168.88.1', keyboardType: TextInputType.url),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: LtrTextField(controller: _user, label: 'Username')),
        const SizedBox(width: 8),
        SizedBox(width: 110, child: LtrTextField(controller: _port, label: 'Port', keyboardType: TextInputType.number)),
      ]),
      const SizedBox(height: 8),
      LtrTextField(controller: _pass, label: 'Password', obscure: true),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('API-SSL (رمزنگاری TLS)'),
        subtitle: Text(_tls ? 'پورت پیش‌فرض 8729' : 'بدون رمزنگاری (8728) — فقط در شبکه مدیریتی مطمئن'),
        value: _tls,
        onChanged: _busy
            ? null
            : (v) => setState(() {
                  _tls = v;
                  _port.text = v ? '8729' : '8728';
                }),
      ),
      if (_tls)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('پذیرش گواهی self-signed'),
          subtitle: const Text('برای روترهایی که گواهی معتبر ندارند؛ در شبکه نامطمئن خطرناک است'),
          value: _selfSigned,
          onChanged: _busy ? null : (v) => setState(() => _selfSigned = v),
        ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(
          onPressed: _busy ? null : _connect,
          icon: const Icon(Icons.link),
          label: Text(_busy ? 'لطفاً صبر کنید…' : 'اتصال'),
        ),
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _saveProfile(),
          icon: const Icon(Icons.lock),
          label: Text(_hasProfile ? 'بروزرسانی پروفایل امن' : 'ذخیره امن مشخصات'),
        ),
        if (_hasProfile)
          OutlinedButton.icon(onPressed: _busy ? null : _deleteProfile, icon: const Icon(Icons.delete_outline), label: const Text('حذف پروفایل')),
      ]),
      if (_busy) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
      StatusText(_status),
      SizedBox(
        width: double.infinity,
        child: FilledButton.tonalIcon(
          onPressed: _busy ? null : _disconnectSubscribers,
          icon: const Icon(Icons.person_remove_alt_1),
          label: const Text('قطع اتصال کاربران (PPP / Hotspot)'),
        ),
      ),
      if (_connected) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(onPressed: _busy ? null : _refresh, icon: const Icon(Icons.refresh), label: const Text('بروزرسانی')),
          OutlinedButton.icon(onPressed: _busy ? null : _reboot, icon: const Icon(Icons.restart_alt), label: const Text('Reboot')),
          OutlinedButton.icon(onPressed: _busy ? null : _changePassword, icon: const Icon(Icons.key), label: const Text('تغییر رمز')),
        ]),
        const SizedBox(height: 8),
        _resourceCard(),
        _interfaceSection(),
        _dhcpServerSection(),
        _conflictSection(conflicts),
        _sessionSection('کاربران PPP/PPPoE', _ppp, ppp: true),
        _sessionSection('کاربران Hotspot', _hotspot, ppp: false),
        _RowsSection('DHCP Leaseها', _leases),
        _RowsSection('ARP (IP ↔ MAC)', _arp),
        _RowsSection('DHCP Alertها', _alerts),
        OutlinedButton.icon(onPressed: _busy ? null : _enableDhcpAlert, icon: const Icon(Icons.shield), label: const Text('فعال‌سازی DHCP Alert روی اینترفیس')),
        _RowsSection('Routeها', _routes),
      ],
      const SizedBox(height: 8),
      const NoteCard('بهتر است برای این برنامه یک کاربر اختصاصی با دسترسی حداقلی بسازید و API-SSL را فقط برای IP مدیریتی باز کنید. پورت API هرگز نباید روی اینترنت عمومی باز باشد. RouterOS باید نسخه ۶.۴۳ یا بالاتر باشد.', icon: Icons.security),
    ]);
  }

  Widget _resourceCard() {
    if (_resources.isEmpty) return const SizedBox.shrink();
    final r = _resources.first;
    final total = int.tryParse(r['total-memory'] ?? '');
    final free = int.tryParse(r['free-memory'] ?? '');
    final mem = (total != null && free != null)
        ? '${((total - free) / 1048576).round()} / ${(total / 1048576).round()} MB'
        : '-';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r['board-name'] ?? 'RouterOS', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 4),
          Text('نسخه: ${r['version'] ?? '-'}  •  Uptime: ${r['uptime'] ?? '-'}'),
          Text('CPU: ${r['cpu-load'] ?? '-'}%  •  RAM: $mem'),
        ]),
      ),
    );
  }

  Widget _interfaceSection() => Card(
        child: ExpansionTile(
          title: Text('پورت‌ها و نرخ لینک (${_interfaces.length})'),
          children: _interfaces.take(150).map((r) {
            final running = r['running'] == 'true';
            final disabled = r['disabled'] == 'true';
            final rate = (r['rate'] ?? '').isEmpty ? '' : ' • نرخ لینک: ${r['rate']}';
            return ListTile(
              dense: true,
              leading: Icon(disabled ? Icons.block : (running ? Icons.check_circle : Icons.portable_wifi_off),
                  color: disabled ? Colors.grey : (running ? Colors.green : Colors.orange)),
              title: Text(r['name'] ?? r['.id'] ?? 'Interface'),
              subtitle: Text('${r['type'] ?? '-'}$rate • MAC: ${r['mac-address'] ?? '-'}${(r['comment'] ?? '').isEmpty ? '' : '\n${r['comment']}'}'),
            );
          }).toList(),
        ),
      );

  Widget _dhcpServerSection() => Card(
        child: ExpansionTile(
          title: Text('DHCP Server (${_dhcp.length})'),
          children: _dhcp.map((r) {
            final enabled = r['disabled'] != 'true';
            return ListTile(
              leading: Icon(enabled ? Icons.dns : Icons.wifi_off, color: enabled ? Colors.green : Colors.orange),
              title: Text(r['name'] ?? r['interface'] ?? 'DHCP Server'),
              subtitle: Text('Interface: ${r['interface'] ?? '-'} • Pool: ${r['address-pool'] ?? '-'} • Lease: ${r['lease-time'] ?? '-'}${r['invalid'] == 'true' ? ' • INVALID' : ''}'),
              trailing: Switch(value: enabled, onChanged: _busy ? null : (v) => _setDhcpServerState(r, v)),
            );
          }).toList(),
        ),
      );

  Widget _conflictSection(List<IpConflict> conflicts) => Card(
        child: ExpansionTile(
          leading: Icon(conflicts.isEmpty ? Icons.verified_outlined : Icons.warning_amber, color: conflicts.isEmpty ? Colors.green : Colors.orange),
          title: Text('تحلیل تعارض IP (${conflicts.length})'),
          subtitle: const Text('تطبیق ARP با DHCP Lease — نتیجه احتمالی است'),
          children: conflicts.isEmpty
              ? const [ListTile(dense: true, title: Text('تعارضی در داده‌های روتر پیدا نشد. (این تضمین نمی‌کند که IP تکراری در شبکه وجود ندارد.)'))]
              : conflicts.take(100).map((c) => ListTile(dense: true, title: Text(c.ip, textDirection: TextDirection.ltr, textAlign: TextAlign.start), subtitle: Text(c.reason))).toList(),
        ),
      );

  Widget _sessionSection(String title, List<ApiRow> rows, {required bool ppp}) => Card(
        child: ExpansionTile(
          title: Text('$title (${rows.length})'),
          children: rows.take(150).map((r) {
            final name = r['name'] ?? r['user'] ?? 'کاربر';
            final detail = ppp
                ? 'IP: ${r['address'] ?? '-'} • Caller ID: ${r['caller-id'] ?? '-'} • مدت: ${r['uptime'] ?? '-'}'
                : 'IP: ${r['address'] ?? '-'} • MAC: ${r['mac-address'] ?? '-'} • مدت: ${r['uptime'] ?? '-'}';
            return ListTile(
              dense: true,
              title: Text(name),
              subtitle: Text(detail),
              trailing: IconButton(
                tooltip: 'قطع این کاربر',
                icon: const Icon(Icons.link_off),
                onPressed: _busy ? null : () => _disconnectOne(r, ppp: ppp),
              ),
            );
          }).toList(),
        ),
      );
}

/// Generic collapsible list of API rows (capped to keep the UI responsive).
class _RowsSection extends StatelessWidget {
  const _RowsSection(this.title, this.rows);
  final String title;
  final List<ApiRow> rows;
  static const _cap = 100;

  String _title(ApiRow r) => r['name'] ?? r['address'] ?? r['dst-address'] ?? r['interface'] ?? r['.id'] ?? 'مورد';

  String _detail(ApiRow r) => r.entries
      .where((e) => e.key != '.id' && e.value.isNotEmpty)
      .map((e) => '${e.key}: ${e.value}')
      .join(' • ');

  @override
  Widget build(BuildContext context) => Card(
        child: ExpansionTile(
          title: Text('$title (${rows.length})'),
          children: [
            for (final r in rows.take(_cap)) ListTile(dense: true, title: Text(_title(r)), subtitle: Text(_detail(r))),
            if (rows.length > _cap)
              Padding(padding: const EdgeInsets.all(12), child: Text('… و ${rows.length - _cap} مورد دیگر')),
          ],
        ),
      );
}
