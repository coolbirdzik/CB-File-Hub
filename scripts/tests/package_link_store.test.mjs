import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { CRT_FILES, checkPackage, findCrtDir, stage } from '../package_link_store.mjs';

const write = (root, files) => {
  for (const [file, content] of Object.entries(files)) {
    const target = path.join(root, file);
    fs.mkdirSync(path.dirname(target), { recursive: true });
    fs.writeFileSync(target, content);
  }
};

const bundle = (t, extra = {}) => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'cb-link-store-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  write(path.join(root, 'release'), {
    'cb_file_hub.exe': 'exe',
    'flutter_windows.dll': 'dll',
    'data/app.so': 'so',
    'openxr_loader.dll': 'dll',
    'libmpv-2.dll': 'dll',
    ...extra,
  });
  write(path.join(root, 'crt'), Object.fromEntries(CRT_FILES.map((file) => [file, 'crt'])));
  return { release: path.join(root, 'release'), output: path.join(root, 'out'), crt: path.join(root, 'crt'), root };
};

test('stages a clean package with the VC++ runtime and no build leftovers', (t) => {
  const { release, output, crt } = bundle(t, {
    'cb_file_hub.lib': 'x', 'cb_file_hub.exp': 'x', 'sub/a.pdb': 'x', 'zlib.dll': 'vcruntime140d.dll',
  });
  stage(release, output, crt);
  assert.deepEqual(checkPackage(output).problems, []);
  for (const file of ['cb_file_hub.lib', 'cb_file_hub.exp', 'sub/a.pdb', 'zlib.dll']) {
    assert.equal(fs.existsSync(path.join(output, file)), false, file);
  }
  assert.ok(fs.existsSync(path.join(output, 'vcruntime140.dll')));
});

test('restaging drops files of the previous package', (t) => {
  const { release, output, crt } = bundle(t);
  stage(release, output, crt);
  write(output, { 'old.dll': 'x' });
  stage(release, output, crt);
  assert.equal(fs.existsSync(path.join(output, 'old.dll')), false);
});

test('reports missing files, other platforms and debug builds', (t) => {
  const { release, output, crt } = bundle(t, { 'steam_api64.dll': 'x', 'bad.dll': 'VCRUNTIME140D.dll' });
  fs.rmSync(path.join(release, 'openxr_loader.dll'));
  stage(release, output, crt);
  assert.deepEqual(checkPackage(output).problems.sort(), [
    'debug build: bad.dll',
    'missing openxr_loader.dll',
    "other platform's library: steam_api64.dll",
  ]);
});

test('never empties a folder that is not an earlier package', (t) => {
  const { release, output, crt, root } = bundle(t);
  write(output, { 'photo.jpg': 'mine' });
  assert.throws(() => stage(release, output, crt), /not an earlier package/);
  assert.ok(fs.existsSync(path.join(output, 'photo.jpg')));
  assert.throws(() => stage(release, path.join(release, 'out'), crt), /must not contain/);
  assert.throws(() => stage(release, root, crt), /not an earlier package/);
});

test('picks the newest Visual C++ runtime by version, not by name order', (t) => {
  const { root } = bundle(t);
  for (const [version, crt] of [['14.9.1', 'VC141'], ['14.52.3', 'VC145'], ['14.44.5', 'VC143']]) {
    fs.mkdirSync(path.join(root, 'vs/18/Community/VC/Redist/MSVC', version, `x64/Microsoft.${crt}.CRT`), { recursive: true });
  }
  assert.match(findCrtDir(path.join(root, 'vs')), /14\.52\.3/);
  assert.equal(findCrtDir(path.join(root, 'none')), null);
});
