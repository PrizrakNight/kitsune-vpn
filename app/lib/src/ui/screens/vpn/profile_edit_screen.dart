import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../models/vpn_profile.dart';
import '../../../services/vpn_platform.dart';
import '../../../state/vpn_store.dart';
import '../../../theme/kitsune_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/diagnostics.dart';

const List<String> _protocols = [
  'vless',
  'vmess',
  'trojan',
  'shadowsocks',
  'hysteria2',
  'wireguard',
  'masque',
  'socks',
  'http',
  'custom',
];
const List<String> _transports = ['', 'xhttp', 'ws', 'grpc', 'httpupgrade', 'kcp'];
const List<String> _ciphers = [
  '2022-blake3-aes-128-gcm',
  '2022-blake3-aes-256-gcm',
  '2022-blake3-chacha20-poly1305',
  'aes-256-gcm',
  'aes-128-gcm',
  'chacha20-ietf-poly1305',
];
const Set<String> _numbers = {'port', 'mtu', 'hopInterval', 'upMbps', 'downMbps'};

/// Creates a profile by hand or edits an existing one.
class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key, this.profile});

  final VpnProfile? profile;

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  late final Map<String, Object?> _fields = {
    ...widget.profile?.fields ?? const {'protocol': 'vless', 'security': 'reality', 'transport': 'xhttp'},
  };
  final Map<String, TextEditingController> _controllers = {};
  bool _busy = false;

  String get _protocol => _fields['protocol']! as String;
  String get _transport => _fields['transport'] as String? ?? '';
  String get _security => _fields['security'] as String? ?? '';

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Fields shown for the current protocol, transport and security, with their labels.
  Map<String, String> _visible(AppStrings s) {
    final v = s.vpn;
    final hasStream = const {'vless', 'vmess', 'trojan'}.contains(_protocol);
    return {
      'name': v.name,
      if (_protocol == 'custom') 'config': 'Xray JSON' else ...{'address': v.address, 'port': v.port},
      ...switch (_protocol) {
        'vless' => {'credential': 'UUID', 'flow': 'Flow', 'encryption': 'Encryption'},
        'vmess' => {'credential': 'UUID'},
        'trojan' || 'shadowsocks' || 'hysteria2' => {'credential': v.password},
        'socks' || 'http' || 'masque' => {'username': v.user, 'credential': v.password},
        'wireguard' => {
          'privateKey': v.privateKey,
          'publicKey': v.publicKey,
          'preSharedKey': 'Pre-shared key',
          'localAddress': v.localAddress,
          'reserved': 'Reserved',
          'mtu': 'MTU',
        },
        _ => const <String, String>{},
      },
      if (_protocol == 'hysteria2') ...{
        'obfsPassword': v.obfsPassword,
        'portRange': v.portRange,
        'upMbps': v.upMbps,
        'downMbps': v.downMbps,
      },
      if (_protocol == 'masque') 'path': v.path,
      if (hasStream)
        ...switch (_transport) {
          'grpc' => {'serviceName': 'Service name', 'authority': 'Authority'},
          'kcp' => {'path': 'Seed'},
          'xhttp' => {'path': v.path, 'host': 'Host', 'mode': 'Mode', 'extra': 'Extra JSON'},
          '' => const <String, String>{},
          _ => {'path': v.path, 'host': 'Host'},
        },
      if (_security.isNotEmpty) ...{'serverName': 'SNI'},
      if (_security.isNotEmpty && _protocol != 'hysteria2') 'fingerprint': 'Fingerprint',
      if (_security == 'reality') ...{
        'publicKey': v.publicKey,
        'shortId': 'Short ID',
        'spiderX': 'SpiderX',
        'mldsa65': 'ML-DSA-65',
      },
      if (_security == 'tls') ...{'alpn': 'ALPN', 'certPin': v.certPin, 'certName': v.certName, 'ech': 'ECH'},
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final visible = _visible(s);
    final hasStream = const {'vless', 'vmess', 'trojan'}.contains(_protocol);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            ScreenHeader(title: widget.profile == null ? s.vpn.newProfile : s.vpn.edit),
            const SizedBox(height: 16),
            _choice(s.vpn.protocol, 'protocol', _protocols, (p) => p == 'custom' ? 'Xray JSON' : protocolLabel(p)),
            if (_protocol == 'shadowsocks') _choice(s.vpn.cipher, 'method', _ciphers, (c) => c),
            if (hasStream)
              _choice(s.vpn.transport, 'transport', _transports, (t) => t.isEmpty ? 'TCP (RAW)' : t.toUpperCase()),
            if (hasStream || _protocol == 'http')
              _choice(
                s.vpn.security,
                'security',
                ['', 'tls', if (_protocol == 'vless' || _protocol == 'trojan') 'reality'],
                (x) => x.isEmpty ? s.vpn.none : x.toUpperCase(),
              ),
            for (final MapEntry(key: key, value: label) in visible.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  key: ValueKey(key),
                  controller: _controller(key),
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: _numbers.contains(key) ? TextInputType.number : null,
                  minLines: key == 'config' ? 8 : 1,
                  maxLines: key == 'config' ? 16 : 1,
                  style: key == 'name' ? null : TextStyles.mono,
                  decoration: InputDecoration(labelText: label),
                ),
              ),
            const SizedBox(height: 8),
            FilledButton(onPressed: _busy ? null : _save, child: Text(s.save)),
          ],
        ),
      ),
    );
  }

  TextEditingController _controller(String key) =>
      _controllers.putIfAbsent(key, () => TextEditingController(text: '${_fields[key] ?? ''}'));

  Widget _choice(String label, String key, List<String> values, String Function(String value) labelOf) {
    final current = _fields[key] as String? ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        key: ValueKey('$key-$_protocol'),
        initialValue: values.contains(current) ? current : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [for (final value in values) DropdownMenuItem(value: value, child: Text(labelOf(value)))],
        onChanged: (value) => setState(() {
          _fields[key] = value;
          if (key == 'protocol') _onProtocolChanged();
        }),
      ),
    );
  }

  /// Resets the choices that the new protocol does not have.
  void _onProtocolChanged() {
    _fields
      ..remove('flow')
      ..['transport'] = _protocol == 'masque' ? 'masque' : ''
      ..['security'] = switch (_protocol) {
        'vless' => 'reality',
        'trojan' || 'hysteria2' || 'masque' => 'tls',
        _ => '',
      };
    if (_protocol == 'shadowsocks') _fields['method'] = _ciphers.first;
  }

  Map<String, Object?> _collect(AppStrings s) {
    final fields = <String, Object?>{
      for (final key in const ['protocol', 'transport', 'security', 'method', 'hopInterval', 'headerType', 'insecure'])
        if (_fields[key] != null && _fields[key] != '') key: _fields[key],
    };
    for (final key in _visible(s).keys) {
      final text = _controller(key).text.trim();
      if (text.isEmpty) continue;
      fields[key] = _numbers.contains(key) ? int.tryParse(text) ?? 0 : text;
    }
    if (_protocol != 'shadowsocks' && _protocol != 'vmess') fields.remove('method');
    return fields;
  }

  Future<void> _save() async {
    final store = VpnScope.read(context);
    final fields = _collect(AppStrings.of(context));
    setState(() => _busy = true);
    try {
      await store.platform.check({
        'nodes': [
          {'id': 'check', 'profile': fields},
        ],
        'settings': const {'mode': 'all'},
      });
      final profile = widget.profile;
      profile == null ? store.add([fields]) : store.updateFields(profile.id, fields);
      if (mounted) Navigator.of(context).pop();
    } on VpnException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, e);
    }
  }
}
