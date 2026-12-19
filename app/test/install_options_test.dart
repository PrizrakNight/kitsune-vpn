import 'package:flutter_test/flutter_test.dart';
import 'package:kitsune/src/models/install_options.dart';

void main() {
  test('defaults are serialized into a quoted params file', () {
    final params = const InstallOptions().toParamsEnv(sshPort: 22, skipSteps: {'step_hysteria'});
    final lines = params.split('\n');
    expect(lines, contains("SSH_PORT='22'"));
    expect(lines, contains("CLIENTS='phone,pc'"));
    expect(lines, contains("ADBLOCK='1'"));
    expect(lines, contains("SKIP='step_hysteria'"));
    expect(lines, contains("EVENTS='1'"));
  });

  test('round-trips through JSON', () {
    const options = InstallOptions(domain: 'vpn.example.com', clients: ['phone'], adblock: false);
    final copy = InstallOptions.fromJson(options.toJson());
    expect(copy.domain, 'vpn.example.com');
    expect(copy.clients, ['phone']);
    expect(copy.adblock, isFalse);
  });

  test('validates profile names and hosts', () {
    expect(InstallOptions.profileNamePattern.hasMatch('laptop-2'), isTrue);
    expect(InstallOptions.profileNamePattern.hasMatch('bad name'), isFalse);
    expect(InstallOptions.hostPattern.hasMatch('www.example.com'), isTrue);
    expect(InstallOptions.hostPattern.hasMatch('not a host'), isFalse);
  });
}
