import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:pinenacl/ed25519.dart' as ed25519;

/// An SSH key pair created on the device.
class GeneratedKey {
  const GeneratedKey({required this.privateKeyPem, required this.publicKeyBody, required this.comment});

  final String privateKeyPem;

  /// Base64 public key blob (the second field of an `authorized_keys` line).
  final String publicKeyBody;
  final String comment;

  /// The full `authorized_keys` line.
  String get authorizedKeysLine => 'ssh-ed25519 $publicKeyBody $comment';
}

/// Creates a new unencrypted ed25519 key.
///
/// The default comment names the app and the creation date, so the key can be
/// recognized in `authorized_keys`.
GeneratedKey generateEd25519Key({String? comment}) {
  comment ??= 'kitsune@android-${DateTime.now().toIso8601String().substring(0, 10)}';
  final signingKey = ed25519.SigningKey.generate();
  final pair = OpenSSHEd25519KeyPair(signingKey.verifyKey.asTypedList, signingKey.asTypedList, comment);
  return GeneratedKey(
    privateKeyPem: pair.toPem(),
    publicKeyBody: base64.encode(pair.toPublicKey().encode()),
    comment: comment,
  );
}

/// Returns the base64 public key body of [privateKeyPem], or `''` if it cannot be read.
String publicKeyBodyOf(String privateKeyPem, {String? passphrase}) {
  try {
    final pairs = SSHKeyPair.fromPem(privateKeyPem, passphrase);
    return pairs.isEmpty ? '' : base64.encode(pairs.first.toPublicKey().encode());
  } on Object {
    return '';
  }
}
