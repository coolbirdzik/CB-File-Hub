#!/usr/bin/env node
// Reproduces the Meta Horizon Store's automatic manifest checks locally for the
// Quest build (docs/features/13-meta-quest.md). Pass either the merged manifest
// (build/app/intermediates/merged_manifest/release/.../AndroidManifest.xml) or a
// built .apk; APKs are decoded with the SDK's apkanalyzer.
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

// https://developers.meta.com/vr/resources/permissions-prohibited/
// "A build that requests a prohibited permission fails store upload."
export const PROHIBITED_PERMISSIONS = new Set(`
ACCEPT_HANDOVER ACCESS_BACKGROUND_LOCATION ACCESS_CHECKIN_PROPERTIES
ACCESS_LOCATION_EXTRA_COMMANDS ACCESS_NOTIFICATION_POLICY ACCOUNT_MANAGER
ACTIVITY_RECOGNITION ADD_VOICEMAIL ANSWER_PHONE_CALLS BIND_ACCESSIBILITY_SERVICE
BIND_APPWIDGET BIND_AUTOFILL_SERVICE BIND_CALL_REDIRECTION_SERVICE
BIND_CARRIER_MESSAGING_CLIENT_SERVICE BIND_CARRIER_MESSAGING_SERVICE
BIND_CARRIER_SERVICES BIND_CHOOSER_TARGET_SERVICE BIND_CONDITION_PROVIDER_SERVICE
BIND_CONTROLS BIND_DEVICE_ADMIN BIND_DREAM_SERVICE BIND_INCALL_SERVICE
BIND_INPUT_METHOD BIND_MIDI_DEVICE_SERVICE BIND_NFC_SERVICE
BIND_NOTIFICATION_LISTENER_SERVICE BIND_PRINT_SERVICE
BIND_QUICK_ACCESS_WALLET_SERVICE BIND_QUICK_SETTINGS_TILE BIND_REMOTEVIEWS
BIND_SCREENING_SERVICE BIND_TELECOM_CONNECTION_SERVICE BIND_TEXT_SERVICE
BIND_TV_INPUT BIND_VISUAL_VOICEMAIL_SERVICE BIND_VOICE_INTERACTION
BIND_VR_LISTENER_SERVICE BIND_WALLPAPER BLUETOOTH_PRIVILEGED BODY_SENSORS
BROADCAST_PACKAGE_REMOVED BROADCAST_SMS BROADCAST_WAP_PUSH CALL_PHONE
CALL_PRIVILEGED CAPTURE_AUDIO_OUTPUT CHANGE_COMPONENT_ENABLED_STATE
CHANGE_CONFIGURATION CLEAR_APP_CACHE CONTROL_LOCATION_UPDATES DELETE_CACHE_FILES
DELETE_PACKAGES DIAGNOSTIC DUMP FACTORY_TEST GET_ACCOUNTS GET_ACCOUNTS_PRIVILEGED
INSTALL_LOCATION_PROVIDER INSTALL_PACKAGES INSTANT_APP_FOREGROUND_SERVICE
LOADER_USAGE_STATS LOCATION_HARDWARE MANAGE_DOCUMENTS MANAGE_MEDIA
MANAGE_ONGOING_CALLS MASTER_CLEAR MEDIA_CONTENT_CONTROL MODIFY_PHONE_STATE
MOUNT_FORMAT_FILESYSTEMS MOUNT_UNMOUNT_FILESYSTEMS PACKAGE_USAGE_STATS
PROCESS_OUTGOING_CALLS QUERY_ALL_PACKAGES READ_CALENDAR READ_CALL_LOG
READ_CONTACTS READ_INPUT_STATE READ_LOGS READ_PHONE_NUMBERS READ_PHONE_STATE
READ_PRECISE_PHONE_STATE READ_SMS READ_VOICEMAIL REBOOT RECEIVE_MMS RECEIVE_SMS
RECEIVE_WAP_PUSH REQUEST_DELETE_PACKAGES REQUEST_INSTALL_PACKAGES
SEND_RESPOND_VIA_MESSAGE SEND_SMS SET_ALWAYS_FINISH SET_ANIMATION_SCALE
SET_DEBUG_APP SET_PROCESS_LIMIT SET_TIME SET_TIME_ZONE
SIGNAL_PERSISTENT_PROCESSES SMS_FINANCIAL_TRANSACTIONS
START_FOREGROUND_SERVICES_FROM_BACKGROUND START_VIEW_PERMISSION_USAGE STATUS_BAR
SYSTEM_ALERT_WINDOW UNINSTALL_SHORTCUT UPDATE_DEVICE_STATS USB_CAMERA
USE_ICC_AUTH_WITH_DEVICE_IDENTIFIER USE_SIP UWB_RANGING WRITE_APN_SETTINGS
WRITE_CALENDAR WRITE_CALL_LOG WRITE_CONTACTS WRITE_GSERVICES
WRITE_SECURE_SETTINGS WRITE_SETTINGS WRITE_VOICEMAIL
`.trim().split(/\s+/));

const attr = (element, name) => {
  const match = element.match(new RegExp(`${name.replace(':', '\\:')}\\s*=\\s*"([^"]*)"`));
  return match ? match[1] : null;
};

const elements = (xml, tag) =>
  [...xml.matchAll(new RegExp(`<${tag}\\b[^>]*>`, 'g'))].map((m) => m[0]);

/** Activity blocks (start tag plus body) so intent filters can be inspected. */
const activities = (xml) =>
  [...xml.matchAll(/<activity\b[^>]*?(?:\/>|>[\s\S]*?<\/activity>)/g)].map((m) => m[0]);

/** Returns a list of human-readable problems; empty means the manifest passes. */
export function checkQuestManifest(xml) {
  const errors = [];
  const text = xml.replace(/<!--[\s\S]*?-->/g, '');

  for (const element of elements(text, 'uses-permission(?:-sdk-23)?')) {
    const name = attr(element, 'android:name') ?? '';
    const short = name.replace(/^android\.permission\./, '');
    if (name.startsWith('android.permission.') && PROHIBITED_PERMISSIONS.has(short)) {
      errors.push(`prohibited permission: ${name}`);
    }
  }

  const manifest = elements(text, 'manifest')[0] ?? '';
  const installLocation = attr(manifest, 'android:installLocation');
  if (installLocation !== 'auto' && installLocation !== '0') {
    errors.push(`android:installLocation must be "auto" (found ${installLocation ?? 'none'})`);
  }

  const application = elements(text, 'application')[0] ?? '';
  if (attr(application, 'android:debuggable') === 'true') {
    errors.push('android:debuggable must be false or unset');
  }

  const devices = elements(text, 'meta-data').find(
    (element) => attr(element, 'android:name') === 'com.oculus.supportedDevices',
  );
  if (!devices) {
    errors.push('missing <meta-data android:name="com.oculus.supportedDevices">');
  } else if (!(attr(devices, 'android:value') ?? '').split('|').includes('quest3')) {
    errors.push('com.oculus.supportedDevices does not list quest3');
  }

  const allActivities = activities(text);
  const immersive = allActivities.some((block) => block.includes('com.oculus.intent.category.VR'));
  const features = elements(text, 'uses-feature');
  const hasGraphicsVersion = features.some((element) =>
    Number(attr(element, 'android:glEsVersion')) > 0 ||
    (attr(element, 'android:name') === 'android.hardware.vulkan.version' &&
      Number(attr(element, 'android:version')) > 0),
  );
  if (!hasGraphicsVersion) {
    errors.push('declare an OpenGL ES or Vulkan version in <uses-feature>');
  }

  const usesSdk = elements(text, 'uses-sdk')[0] ?? '';
  const minSdk = Number(attr(usesSdk, 'android:minSdkVersion'));
  const targetSdk = Number(attr(usesSdk, 'android:targetSdkVersion'));
  if (!(minSdk >= 29 && minSdk <= 34)) {
    errors.push(`minSdkVersion must be 29-34 (found ${minSdk || 'none'})`);
  }
  if (immersive ? targetSdk !== 34 : !(targetSdk >= 34 && targetSdk <= 37)) {
    errors.push(
      `targetSdkVersion must be ${immersive ? '34 for apps with an immersive activity' : '34-37'} (found ${targetSdk || 'none'})`,
    );
  }

  if (immersive) {
    const headtracking = features.find(
      (element) => attr(element, 'android:name') === 'android.hardware.vr.headtracking',
    );
    if (!headtracking) {
      errors.push('immersive activity present but android.hardware.vr.headtracking is not declared');
    }
  }

  const launcher = allActivities.find(
    (block) => block.includes('android.intent.action.MAIN') &&
      block.includes('android.intent.category.LAUNCHER'),
  );
  if (!launcher) {
    errors.push('no launcher activity (MAIN + LAUNCHER)');
  } else {
    const start = launcher.match(/<activity\b[^>]*>/)[0];
    if (attr(start, 'android:excludeFromRecents') !== 'true') {
      errors.push('launch activity must set android:excludeFromRecents="true"');
    }
    if (!/<layout\b/.test(launcher)) {
      errors.push('launch activity has no <layout> panel size');
    }
  }
  return errors;
}

function readManifest(path) {
  if (!path.toLowerCase().endsWith('.apk')) return readFileSync(path, 'utf8');
  const sdk = process.env.ANDROID_HOME ?? process.env.ANDROID_SDK_ROOT;
  const exe = process.platform === 'win32' ? 'apkanalyzer.bat' : 'apkanalyzer';
  const candidates = sdk
    ? [join(sdk, 'cmdline-tools', 'latest', 'bin', exe), join(sdk, 'tools', 'bin', exe)]
    : [];
  const tool = candidates.find((candidate) => existsSync(candidate)) ?? exe;
  return execFileSync(tool, ['manifest', 'print', path], {
    encoding: 'utf8',
    shell: process.platform === 'win32',
  });
}

if (import.meta.url === pathToFileURL(resolve(process.argv[1] ?? '')).href) {
  const path = process.argv[2];
  if (!path) {
    console.error('usage: check_quest_manifest.mjs <AndroidManifest.xml|app.apk>');
    process.exit(2);
  }
  const errors = checkQuestManifest(readManifest(resolve(path)));
  if (errors.length) {
    for (const error of errors) console.error(`::error::${error}`);
    process.exit(1);
  }
  console.log(`Quest manifest OK: ${path}`);
}
