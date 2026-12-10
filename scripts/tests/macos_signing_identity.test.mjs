import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const helper = fileURLToPath(new URL('../macos_signing_identity.sh', import.meta.url));
const expired = 'A'.repeat(40);
const wrongTeam = 'B'.repeat(40);
const expected = 'C'.repeat(40);

function resolveIdentity(teamId, required = '1') {
  const result = spawnSync('/bin/bash', ['-ec', `
    source "$1"
    security() {
      case "$1" in
        find-identity)
          printf '%s\\n' '  1) ${expired} "Apple Development: Example" (CSSMERR_TP_CERT_EXPIRED)' \\
            '  2) ${wrongTeam} "Apple Development: Example"' \\
            '  3) ${expected} "Apple Development: Example"'
          ;;
        find-certificate)
          printf '%s\\n' 'SHA-1 hash: ${wrongTeam}' 'organizationalUnitName = OTHERTEAM1' \\
            'SHA-1 hash: ${expected}' 'organizationalUnitName = SIGNTEAM01'
          ;;
        *) return 1 ;;
      esac
    }
    openssl() { cat; }

    if ! MACOS_SIGNING_KEYCHAIN="test keychain" MACOS_REQUIRE_SIGN_IDENTITY="$2" \\
        resolve_macos_sign_identity; then
      exit 1
    fi
  `, 'macOS signing test', helper, required], {
    encoding: 'utf8',
    timeout: 30_000,
    env: { ...process.env, MACOS_TEAM_ID: teamId },
  });
  assert.ifError(result.error);
  return result;
}

test('system Bash loads the signing resolver and selects the requested team', () => {
  const result = resolveIdentity('SIGNTEAM01');
  assert.equal(result.status, 0, result.stderr);
  assert.equal(result.stdout.trim(), expected);
});

test('a missing team fails preflight and falls back to ad-hoc for local builds', () => {
  const required = resolveIdentity('MISSING001');
  assert.equal(required.status, 1, required.stderr);
  assert.equal(required.stderr, '');
  assert.equal(required.stdout, '');

  const optional = resolveIdentity('MISSING001', '0');
  assert.equal(optional.status, 0, optional.stderr);
  assert.equal(optional.stdout.trim(), '-');
});
