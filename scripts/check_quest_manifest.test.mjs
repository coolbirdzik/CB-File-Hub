import assert from 'node:assert/strict';
import test from 'node:test';
import { checkQuestManifest } from './check_quest_manifest.mjs';

function manifest({
  permissions = ['android.permission.INTERNET'],
  installLocation = 'auto',
  devices = 'quest3|quest3s',
  targetSdk = 34,
  immersive = true,
  headtracking = true,
  graphics = '<uses-feature android:glEsVersion="0x00030000" android:required="true" />',
  excludeFromRecents = true,
  layout = true,
} = {}) {
  return `<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    ${installLocation ? `android:installLocation="${installLocation}"` : ''}>
  <uses-sdk android:minSdkVersion="32" android:targetSdkVersion="${targetSdk}" />
  ${graphics}
  ${headtracking ? '<uses-feature android:name="android.hardware.vr.headtracking" android:required="true" />' : ''}
  ${permissions.map((p) => `<uses-permission android:name="${p}" />`).join('\n')}
  <application android:label="CB File Hub">
    ${devices ? `<meta-data android:name="com.oculus.supportedDevices" android:value="${devices}" />` : ''}
    <activity android:name=".MainActivity" ${excludeFromRecents ? 'android:excludeFromRecents="true"' : ''}>
      ${layout ? '<layout android:defaultWidth="1024dp" android:defaultHeight="640dp" />' : ''}
      <intent-filter>
        <action android:name="android.intent.action.MAIN" />
        <category android:name="android.intent.category.LAUNCHER" />
      </intent-filter>
    </activity>
    ${immersive ? `<activity android:name=".vr.VrVideoActivity">
      <intent-filter>
        <action android:name="android.intent.action.MAIN" />
        <category android:name="com.oculus.intent.category.VR" />
      </intent-filter>
    </activity>` : ''}
  </application>
</manifest>`;
}

test('a store-ready hybrid manifest passes', () => {
  assert.deepEqual(checkQuestManifest(manifest()), []);
});

test('a graphics API version is required', () => {
  assert.deepEqual(checkQuestManifest(manifest({ graphics: '' })), [
    'declare an OpenGL ES or Vulkan version in <uses-feature>',
  ]);
  assert.deepEqual(checkQuestManifest(manifest({
    graphics: '<uses-feature android:name="android.hardware.vulkan.version" android:version="0x00400000" />',
  })), []);
});

test('prohibited permissions fail, including ones in comments only when live', () => {
  const errors = checkQuestManifest(manifest({
    permissions: ['android.permission.READ_PHONE_STATE', 'android.permission.INTERNET'],
  }));
  assert.deepEqual(errors, ['prohibited permission: android.permission.READ_PHONE_STATE']);
  const commented = manifest().replace(
    '<application',
    '<!-- <uses-permission android:name="android.permission.READ_SMS" /> --><application',
  );
  assert.deepEqual(checkQuestManifest(commented), []);
});

test('store metadata is required', () => {
  const errors = checkQuestManifest(manifest({
    installLocation: null,
    devices: null,
    excludeFromRecents: false,
    layout: false,
  }));
  assert.equal(errors.length, 4);
});

test('immersive apps must target 34 and declare headtracking; 2D-only may target 37', () => {
  assert.equal(checkQuestManifest(manifest({ targetSdk: 36 })).length, 1);
  assert.equal(checkQuestManifest(manifest({ headtracking: false })).length, 1);
  assert.deepEqual(
    checkQuestManifest(manifest({ immersive: false, headtracking: false, targetSdk: 37 })),
    [],
  );
});
