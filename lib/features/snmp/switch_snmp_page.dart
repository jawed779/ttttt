import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/widgets.dart';
import 'snmp_client.dart';

const _ifDescr = '1.3.6.1.2.1.2.2.1.2';
const _ifOper = '1.3.6.1.2.1.2.2.1.8';
const _ifSpeed = '1.3.6.1.2.1.2.2.1.5';
const _ifHighSpeed = '1.3.6.1.2.1.31.1.1.1.15';
const _fdbMac = '1.3.6.1.2.1.17.4.3.1.1';
const _fdbPort = '1.3.6.1.2.1.17.4.3.1.2';
const _qFdbPort = '1.3.6.1.2.1.17.7.1.2.2.1.2'; // Q-BRIDGE (VLAN-aware) FDB
const _basePortIf = '1.3.6.1.2.1.17.1.4.1.2';
const _sysDescr = '1.3.6.1.2.1.1.1';
const _sysName = '1.3.6.1.2.1.1.5';

class _PortRow {
  const _PortRow(this.index, this.name, this.up, this.speed);
  final int index;
  final String name;
  final bool? up;
  final String speed;
}

class _MacRow {
  const _MacRow(this.mac, this.port, this.vlan);
  final String mac, port;
  final String? vlan;
}

class SwitchSnmpPage extends StatefulWidget {
  const SwitchSnmpPage({super.key});
  @override
  State<SwitchSnmpPage> createState() => _SwitchSnmpPageState();
}

class _SwitchSnmpPageState extends State<SwitchSnmpPage> {
  final _host = TextEditingController();
  final _community = TextEditingController(text: 'public');
  final _filter = TextEditingController();
  bool _v1 = false;
  bool _busy = false;
  String _status = 'IP سوییچ و SNMP Read Community را وارد کنید.';
  String _device = '';
  List<_PortRow> _ports = [];
  List<_MacRow> _macs = [];

  @override
  void dispose() {
    _host.dispose();
    _community.dispose();
    _filter.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final host = _host.text.trim();
    final community = _community.text.trim();
    if (host.isEmpty || community.isEmpty) {
      setState(() => _status = 'IP و Community الزامی است.');
      return;
    }
    setState(() {
      _busy = true;
      _status = 'در حال خواندن اطلاعات SNMP…';
      _ports = [];
      _macs = [];
      _device = '';
    });

    Future<Map<String, String>> walk(String oid, {bool optional = true, int max = 2000}) async {
      try {
        return await SnmpClient(host: host, community: community, version: _v1 ? 0 : 1).walk(oid, maxRows: max);
      } on TimeoutException {
        if (optional) return <String, String>{};
        rethrow;
      }
    }

    try {
      // ifDescr is mandatory: if it times out the device is unreachable / wrong community.
      final r = await Future.wait([
        walk(_ifDescr, optional: false),
        walk(_ifOper),
        walk(_ifSpeed),
        walk(_ifHighSpeed),
        walk(_sysDescr, max: 1),
        walk(_sysName, max: 1),
        walk(_fdbMac),
        walk(_fdbPort),
        walk(_qFdbPort),
        walk(_basePortIf),
      ]);
      final names = r[0], oper = r[1], speed = r[2], high = r[3];
      final sysDescr = r[4].values.isEmpty ? '' : r[4].values.first;
      final sysName = r[5].values.isEmpty ? '' : r[5].values.first;
      final fdbMac = r[6], fdbPort = r[7], qFdb = r[8], basePortIf = r[9];

      final ports = <_PortRow>[];
      names.forEach((oid, name) {
        final idx = oid.substring(_ifDescr.length + 1);
        final index = int.tryParse(idx);
        if (index == null) return;
        final state = oper['$_ifOper.$idx'];
        final up = state == '1' ? true : (state == '2' ? false : null);
        final h = int.tryParse(high['$_ifHighSpeed.$idx'] ?? '');
        final s = int.tryParse(speed['$_ifSpeed.$idx'] ?? '');
        String mbps = 'نامشخص';
        if (h != null && h > 0) {
          mbps = '$h Mbps';
        } else if (s != null && s > 0) {
          mbps = '${s ~/ 1000000} Mbps';
        }
        ports.add(_PortRow(index, name, up, up == false ? '—' : mbps));
      });
      ports.sort((a, b) => a.index.compareTo(b.index));

      String portName(String bridgePort) {
        final ifIndex = basePortIf['$_basePortIf.$bridgePort'];
        final n = ifIndex == null ? null : names['$_ifDescr.$ifIndex'];
        return n ?? 'Bridge port $bridgePort';
      }

      final macs = <_MacRow>[];
      fdbMac.forEach((oid, mac) {
        final suffix = oid.substring(_fdbMac.length + 1);
        macs.add(_MacRow(mac, portName(fdbPort['$_fdbPort.$suffix'] ?? '?'), null));
      });
      if (macs.isEmpty) {
        qFdb.forEach((oid, bridgePort) {
          final parts = oid.substring(_qFdbPort.length + 1).split('.');
          if (parts.length < 7) return;
          final bytes = parts.sublist(parts.length - 6).map(int.tryParse).toList();
          if (bytes.any((b) => b == null)) return;
          final mac = bytes.map((b) => b!.toRadixString(16).padLeft(2, '0')).join(':');
          macs.add(_MacRow(mac, portName(bridgePort), parts.first));
        });
      }

      if (!mounted) return;
      setState(() {
        _device = [sysName, sysDescr].where((s) => s.isNotEmpty).join(' — ');
        _ports = ports;
        _macs = macs;
        _status = 'خواندن کامل شد: ${ports.length} پورت و ${macs.length} رکورد MAC.';
      });
    } on TimeoutException {
      if (mounted) setState(() => _status = 'سوییچ پاسخ SNMP نداد. IP، فعال بودن SNMP، UDP/161، Community و نسخه (v1/v2c) را بررسی کنید.');
    } catch (e) {
      if (mounted) setState(() => _status = 'خطا: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyMacs() async {
    final text = _macs.map((m) => '${m.mac}\t${m.port}${m.vlan == null ? '' : '\tVLAN ${m.vlan}'}').join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => _status = 'جدول MAC در کلیپ‌بورد کپی شد.');
  }

  @override
  Widget build(BuildContext context) {
    final q = _filter.text.trim().toLowerCase();
    final macs = q.isEmpty ? _macs : _macs.where((m) => m.mac.contains(q) || m.port.toLowerCase().contains(q)).toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      const PageTitle('مدیریت سوییچ با SNMP'),
      LtrTextField(controller: _host, label: 'IP سوییچ', hint: '192.168.1.2', keyboardType: TextInputType.url),
      const SizedBox(height: 8),
      LtrTextField(controller: _community, label: 'SNMP Read Community'),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('استفاده از SNMP v1'),
        subtitle: const Text('خاموش = v2c (پیش‌فرض)'),
        value: _v1,
        onChanged: _busy ? null : (v) => setState(() => _v1 = v),
      ),
      FilledButton.icon(
        onPressed: _busy ? null : _load,
        icon: const Icon(Icons.hub),
        label: Text(_busy ? 'در حال خواندن…' : 'خواندن اطلاعات سوییچ'),
      ),
      if (_busy) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
      StatusText(_status),
      if (_device.isNotEmpty) Card(child: ListTile(leading: const Icon(Icons.dns), title: const Text('دستگاه'), subtitle: Text(_device))),
      Card(
        child: ExpansionTile(
          initiallyExpanded: true,
          title: Text('وضعیت پورت‌ها و سرعت مذاکره‌شده (${_ports.length})'),
          children: _ports
              .map((p) => ListTile(
                    dense: true,
                    leading: Icon(p.up == null ? Icons.help_outline : (p.up! ? Icons.check_circle : Icons.cancel),
                        color: p.up == null ? Colors.grey : (p.up! ? Colors.green : Colors.redAccent)),
                    title: Text('Port ${p.index} • ${p.name}', textDirection: TextDirection.ltr, textAlign: TextAlign.start),
                    subtitle: Text('وضعیت: ${p.up == null ? 'نامشخص' : (p.up! ? 'UP' : 'DOWN')} • سرعت: ${p.speed}'),
                  ))
              .toList(),
        ),
      ),
      Card(
        child: ExpansionTile(
          title: Text('جدول MAC و پورت فیزیکی (${macs.length}${macs.length == _macs.length ? '' : ' از ${_macs.length}'})'),
          children: [
            if (_macs.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Expanded(child: TextField(controller: _filter, textDirection: TextDirection.ltr, onChanged: (_) => setState(() {}), decoration: const InputDecoration(hintText: 'جستجوی MAC یا پورت', isDense: true))),
                  IconButton(onPressed: _copyMacs, tooltip: 'کپی', icon: const Icon(Icons.copy)),
                ]),
              ),
            for (final m in macs.take(300))
              ListTile(
                dense: true,
                title: Text(m.mac, textDirection: TextDirection.ltr, textAlign: TextAlign.start),
                subtitle: Text('پورت: ${m.port}${m.vlan == null ? '' : ' • VLAN ${m.vlan}'}'),
              ),
            if (macs.length > 300) Padding(padding: const EdgeInsets.all(12), child: Text('… و ${macs.length - 300} مورد دیگر (از جستجو استفاده کنید)')),
          ],
        ),
      ),
      const NoteCard('SNMP v1/v2c رمزنگاری ندارد: Community پیش‌فرض public را عوض کنید، فقط Read-only و محدود به IP مدیریت. پشتیبانی جدول MAC به مدل سوییچ و فعال بودن Bridge/Q-BRIDGE MIB بستگی دارد؛ SNMPv3 هنوز پشتیبانی نمی‌شود. سرعت نمایش‌داده‌شده ظرفیت مذاکره‌شده لینک است، نه ترافیک لحظه‌ای.', icon: Icons.security),
    ]);
  }
}
