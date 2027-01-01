import 'package:cb_file_manager/services/ssh/ssh_profile_store.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('SSH links preserve ports and IPv6 without vault credentials', () {
    const profile = SshProfile(
      id: '1',
      name: 'Work',
      host: '2001:db8::1',
      username: 'alice',
      port: 2222,
      password: 'secret',
      keyId: 'vault-key',
      proxyId: 'vault-proxy',
    );
    expect(profile.sshLink, 'ssh://alice@[2001:db8::1]:2222');
    expect(profile.sshCommand, "ssh -p 2222 -l 'alice' -- '2001:db8::1'");
    expect(profile.sshCommand, isNot(contains('secret')));
    expect(profile.sshCommand, isNot(contains('vault')));
  });
  test('SSH link encodes usernames as one URI and shell argument', () {
    const username = "domain\\o'connor@work;\u0024(test)";
    const profile = SshProfile(
      id: '2',
      name: 'Test',
      host: 'example.test',
      username: username,
    );
    final uri = Uri.parse(profile.sshLink);
    expect(Uri.decodeComponent(uri.userInfo), username);
    expect(uri.port, 22);
    expect(profile.sshLink, isNot(contains("'")));
    expect(profile.sshLink, isNot(contains(';')));
    expect(profile.sshLink, isNot(contains('\u0024')));
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(
      profile.sshCommand,
      r"ssh -p 22 -l 'domain\o''connor@work;$(test)' -- 'example.test'",
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(
      profile.sshCommand,
      r'''ssh -p 22 -l 'domain\o'"'"'connor@work;$(test)' -- 'example.test' '''
          .trim(),
    );
  });
  test(
    'generated Ed25519 key imports and retains the same public identity',
    () {
      final key = SshStoredKey.generate('developer');
      expect(key.publicKey, startsWith('ssh-ed25519 '));
      final imported = SshStoredKey.import('developer', key.pem);
      expect(imported.fingerprint, key.fingerprint);
      expect(imported.publicKey, key.publicKey);
      final pair = SSHKeyPair.fromPem(key.pem).single as OpenSSHEd25519KeyPair;
      final encrypted = pair.toPem(passphrase: 'test-only-passphrase');
      expect(
        () => SshStoredKey.import('key', encrypted, 'wrong'),
        throwsA(anything),
      );
      expect(
        SshStoredKey.import(
          'key',
          encrypted,
          'test-only-passphrase',
        ).fingerprint,
        key.fingerprint,
      );
    },
  );
  test(
    'profiles, keys and fingerprints survive reload; referenced keys cannot be deleted',
    () async {
      final store = SshProfileStore();
      final key = SshStoredKey.generate('work');
      await store.saveKey(key);
      await Future.wait([
        store.saveProfile(
          SshProfile(
            id: '1',
            name: 'dev',
            host: 'localhost',
            username: 'alice',
            keyId: key.id,
          ),
        ),
        store.saveProfile(
          const SshProfile(
            id: '2',
            name: 'ops',
            host: 'localhost',
            username: 'bob',
            port: 2222,
            password: 'test-password',
          ),
        ),
        store.trust('localhost', 22, 'SHA256:fixture'),
      ]);
      final restored = SshProfileStore();
      await restored.load();
      expect(restored.profiles, hasLength(2));
      expect(restored.keys.single.fingerprint, key.fingerprint);
      expect(restored.knownHosts['localhost:22'], 'SHA256:fixture');
      await expectLater(store.deleteKey(key.id), throwsStateError);
      expect(store.keys, hasLength(1));
      await store.deleteProfile('1');
      await store.deleteKey(key.id);
      await store.forgetHost('localhost:22');
      final finalStore = SshProfileStore();
      await finalStore.load();
      expect(finalStore.keys, isEmpty);
      expect(finalStore.knownHosts, isEmpty);
      expect(finalStore.profiles.single.password, 'test-password');
    },
  );

  test(
    'a write from one app instance keeps hosts saved by another instance',
    () async {
      // The dev build and the installed release share one vault item.
      final release = SshProfileStore();
      final dev = SshProfileStore();
      await release.load();
      await dev.load();
      await dev.saveProfile(
        const SshProfile(id: 'd', name: 'dev', host: 'a', username: 'u'),
      );
      // The release copy still holds the snapshot from before dev's save.
      await release.trust('b', 22, 'SHA256:release');
      await release.saveProfile(
        const SshProfile(id: 'r', name: 'rel', host: 'b', username: 'u'),
      );
      expect(release.profiles.map((p) => p.id), containsAll(['d', 'r']));
      final reloaded = SshProfileStore();
      await reloaded.load();
      expect(reloaded.profiles.map((p) => p.id), containsAll(['d', 'r']));
      expect(reloaded.knownHosts['b:22'], 'SHA256:release');
    },
  );

  test(
    'edits keep creation and last-use dates; markUsed records use',
    () async {
      final store = SshProfileStore();
      await store.saveProfile(
        const SshProfile(id: '1', name: 'box', host: 'h', username: 'u'),
      );
      final created = store.profiles.single.createdAt;
      expect(created, isNotNull);
      expect(store.profiles.single.lastUsedAt, isNull);
      final used = DateTime(2026, 1, 2, 3, 4, 5);
      await store.markUsed('1', used);
      // An unsaved profile is not written.
      await store.markUsed('');
      await store.markUsed('missing');
      // The host dialog rebuilds the profile without its dates.
      await store.saveProfile(
        const SshProfile(id: '1', name: 'renamed', host: 'h', username: 'u'),
      );
      final reloaded = SshProfileStore();
      await reloaded.load();
      final profile = reloaded.profiles.single;
      expect(profile.name, 'renamed');
      expect(profile.createdAt, created);
      expect(profile.lastUsedAt, used);
    },
  );

  test('profiles saved before dates were kept load without them', () {
    final profile = SshProfile.fromJson({
      'id': '1',
      'name': 'old',
      'host': 'h',
      'username': 'u',
    });
    expect(profile.createdAt, isNull);
    expect(profile.lastUsedAt, isNull);
    expect(profile.toJson().containsKey('createdAt'), isFalse);
  });

  test('refresh waits for an already queued first save', () async {
    final store = SshProfileStore();
    var saved = false;
    final save = store
        .saveProfile(
          const SshProfile(id: '1', name: 'first', host: 'a', username: 'u'),
        )
        .then((_) => saved = true);
    await store.refresh();
    expect(saved, isTrue);
    expect(store.profiles.single.id, '1');
    await save;
  });

  test(
    'refresh keeps the last good hosts on failure and retries without writing',
    () async {
      final storage = _UnreadableVault();
      final store = SshProfileStore(storage: storage);
      final other = SshProfileStore(storage: storage);
      await other.saveProfile(
        const SshProfile(id: '1', name: 'first', host: 'a', username: 'u'),
      );
      var notifications = 0;
      store.addListener(() => notifications++);
      await store.refresh();
      expect(notifications, 1);
      await other.saveProfile(
        const SshProfile(id: '2', name: 'second', host: 'b', username: 'u'),
      );
      final writes = storage.writes;
      storage.failReads = true;
      await expectLater(store.refresh(), throwsStateError);
      expect(store.profiles.single.id, '1');
      expect(notifications, 1);
      storage.failReads = false;
      await store.refresh();
      expect(store.profiles.map((p) => p.id), ['1', '2']);
      await store.refresh();
      expect(notifications, 2);
      expect(storage.writes, writes);
    },
  );

  test('a failed vault read aborts the change without writing', () async {
    final storage = _UnreadableVault();
    final store = SshProfileStore(storage: storage);
    await store.saveProfile(
      const SshProfile(id: '1', name: 'kept', host: 'h', username: 'u'),
    );
    storage.failReads = true;
    final writes = storage.writes;
    await expectLater(store.deleteProfile('1'), throwsStateError);
    expect(storage.writes, writes);
    expect(store.profiles.single.id, '1');
    storage.failReads = false;
    final reloaded = SshProfileStore(storage: storage);
    await reloaded.load();
    expect(reloaded.profiles.single.name, 'kept');
  });
}

/// A keychain read the user cancelled or that the OS refused.
class _UnreadableVault extends FlutterSecureStorage {
  bool failReads = false;
  int writes = 0;
  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) {
    if (failReads) throw StateError('Keychain access denied');
    return super.read(key: key);
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) {
    writes++;
    return super.write(key: key, value: value);
  }
}
