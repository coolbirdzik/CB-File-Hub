import assert from 'node:assert/strict';
import { execFile, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import { createServer } from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

// Exercise the real build function with fake Flutter/package commands. Never
// source build.sh: its main dispatcher could run a real build or read .env.
const source = fs.readFileSync(new URL('../build.sh', import.meta.url), 'utf8')
  .replaceAll('\r\n', '\n');
const start = source.indexOf('build_windows_portable() {');
const end = source.indexOf('\n# Build Windows EXE', start);
assert.ok(start >= 0 && end > start);
const buildFunction = source.slice(start, end);
const shellQuote = (value) => `'${value.replaceAll("'", "'\\''")}'`;
const bash = process.platform === 'win32'
  ? path.join(process.env.ProgramFiles || 'C:/Program Files', 'Git/bin/bash.exe')
  : 'bash';

for (const runtime of [
  {
    name: 'aria2',
    prefix: 'aria2-1.37.0-win-64bit-build1',
    files: ['aria2c.exe', 'COPYING', 'LICENSE.OpenSSL', 'README.mingw', 'README.html', 'AUTHORS'],
    version: '1.37.0',
  },
  {
    name: 'llama',
    prefix: '',
    files: ['ggml-base.dll', 'ggml-cpu-x64.dll', 'ggml-vulkan.dll', 'ggml.dll', 'libomp.dll',
      'LICENSE-LLVM-OpenMP', 'llama-common.dll', 'llama.dll', 'llama-server-impl.dll', 'mtmd.dll',
      'llama-server.exe'],
    version: 'b10809',
  },
]) {
  test(`${runtime.name} fetch works without unzip, validates the archive and reuses the cache`, (t) => {
    const temporary = fs.mkdtempSync(path.join(os.tmpdir(), 'cb-runtime-'));
    t.after(() => fs.rmSync(temporary, { recursive: true, force: true }));
    const scripts = path.join(temporary, 'scripts');
    fs.mkdirSync(scripts);
    fs.copyFileSync(new URL('../windows_runtime_zip.sh', import.meta.url),
      path.join(scripts, 'windows_runtime_zip.sh'));
    const fetcher = `fetch_${runtime.name}_runtime.sh`;
    const original = fs.readFileSync(new URL(`../${fetcher}`, import.meta.url), 'utf8');
    const payload = path.join(temporary, 'payload');
    const content = path.join(payload, runtime.prefix);
    fs.mkdirSync(content, { recursive: true });
    for (const file of [...runtime.files, 'unbundled.exe']) {
      fs.writeFileSync(path.join(content, file), `fixture: ${file}`);
    }
    const archive = path.join(temporary, 'fixture.zip');
    const makeArchive = () => {
      const entries = runtime.prefix ? [runtime.prefix] : fs.readdirSync(content);
      const result = spawnSync('cmake', ['-E', 'tar', 'cf', archive, '--format=zip', ...entries],
        { cwd: payload, encoding: 'utf8', timeout: 30_000 });
      assert.ifError(result.error);
      assert.equal(result.status, 0, result.stdout + result.stderr);
      const digest = createHash('sha256').update(fs.readFileSync(archive)).digest('hex');
      fs.writeFileSync(path.join(scripts, fetcher), original.replace(/[a-f0-9]{64}/, digest));
      return digest;
    };
    const digest = makeArchive();
    const driver = path.join(temporary, 'fetch.sh');
    fs.writeFileSync(driver, `
set -e
cd ${shellQuote(temporary.replaceAll('\\', '/'))}
# Reproduce a host where unzip cannot execute. The actual downloader must
# still succeed; no archive extraction command is mocked.
unzip() { return 127; }
curl() {
  echo downloaded >> download-count
  while [ "$#" -gt 0 ]; do
    if [ "$1" = "-o" ]; then cp fixture.zip "$2"; return; fi
    shift
  done
  return 1
}
export -f unzip curl
bash "scripts/${fetcher}" "$@"
`);
    const run = (...args) => {
      const result = spawnSync(bash, [driver.replaceAll('\\', '/'), ...args],
        { encoding: 'utf8', timeout: 30_000 });
      assert.ifError(result.error);
      return { status: result.status, output: result.stdout + result.stderr };
    };
    const destination = path.join(temporary, 'cb_file_manager/windows', runtime.name);
    const marker = path.join(destination, '.runtime-version');
    const checkInstalled = () => {
      for (const file of runtime.files) {
        assert.equal(fs.readFileSync(path.join(destination, file), 'utf8'), `fixture: ${file}`);
      }
      assert.equal(fs.existsSync(path.join(destination, 'unbundled.exe')), false);
      assert.equal(fs.readFileSync(marker, 'utf8').trim(), `${runtime.version} ${digest}`);
    };
    let result = run();
    assert.equal(result.status, 0, result.output);
    checkInstalled();
    if (runtime.name === 'aria2') {
      assert.match(fs.readFileSync(path.join(destination, 'SOURCE.txt'), 'utf8'), /Corresponding source:/);
    }
    result = run();
    assert.equal(result.status, 0, result.output);
    assert.equal(fs.readFileSync(path.join(temporary, 'download-count'), 'utf8'), 'downloaded\n');

    // A checksum mismatch or missing member must not damage a ready runtime.
    fs.appendFileSync(archive, 'invalid');
    result = run('--force');
    assert.notEqual(result.status, 0, result.output);
    assert.match(result.output, /checksum mismatch/);
    checkInstalled();
    fs.unlinkSync(path.join(content, runtime.files.at(-1)));
    fs.writeFileSync(path.join(content, runtime.files[0]), 'replacement');
    makeArchive();
    result = run('--force');
    assert.notEqual(result.status, 0, result.output);
    checkInstalled();
    assert.equal(fs.readdirSync(path.dirname(destination)).some((file) => file.startsWith('runtime-')), false);
  });
}

test('clean Windows configure installs native assets produced later by Flutter', (t) => {
  const temporary = fs.mkdtempSync(path.join(os.tmpdir(), 'cb-native-assets-install-'));
  t.after(() => fs.rmSync(temporary, { recursive: true, force: true }));
  const cmakeSource = fs.readFileSync(new URL('../../cb_file_manager/windows/CMakeLists.txt', import.meta.url), 'utf8')
    .replaceAll('\r\n', '\n');
  const start = cmakeSource.indexOf('set(NATIVE_ASSETS_DIR ');
  const end = cmakeSource.indexOf('\n# Fully re-copy the assets directory', start);
  assert.ok(start >= 0 && end > start);
  fs.writeFileSync(path.join(temporary, 'CMakeLists.txt'), `
cmake_minimum_required(VERSION 3.14)
# No compilation or make invocation: only generate and execute cmake_install.cmake.
set(CMAKE_MAKE_PROGRAM "\${CMAKE_COMMAND}" CACHE FILEPATH "Unused by this install-only fixture")
project(native_assets_install NONE)
set(PROJECT_BUILD_DIR "\${CMAKE_BINARY_DIR}/flutter-assemble")
set(INSTALL_BUNDLE_LIB_DIR "\${CMAKE_BINARY_DIR}/bundle")
${cmakeSource.slice(start, end)}
`);
  const build = path.join(temporary, 'build');
  const configure = spawnSync('cmake', ['-S', temporary, '-B', build, '-G', 'Unix Makefiles'], {
    encoding: 'utf8', timeout: 30_000,
  });
  assert.ifError(configure.error);
  assert.equal(configure.status, 0, configure.stdout + configure.stderr);
  const nativeAssets = path.join(build, 'flutter-assemble/native_assets/windows');
  assert.equal(fs.existsSync(nativeAssets), false);
  const emptyInstall = spawnSync('cmake', ['--install', build, '--component', 'Runtime'], {
    encoding: 'utf8', timeout: 30_000,
  });
  assert.ifError(emptyInstall.error);
  assert.equal(emptyInstall.status, 0, emptyInstall.stdout + emptyInstall.stderr);
  // flutter_assemble runs after CMake configure and before INSTALL.vcxproj.
  fs.mkdirSync(nativeAssets, { recursive: true });
  const files = ['webgpu_dawn.dll', 'libLiteRt.dll', 'LiteRtLm.dll', 'native_assets.json'];
  for (const name of files) fs.writeFileSync(path.join(nativeAssets, name), `fixture: ${name}`);
  const install = spawnSync('cmake', ['--install', build, '--component', 'Runtime'], {
    encoding: 'utf8', timeout: 30_000,
  });
  assert.ifError(install.error);
  assert.equal(install.status, 0, install.stdout + install.stderr);
  for (const name of files) {
    assert.equal(fs.readFileSync(path.join(build, 'bundle', name), 'utf8'), `fixture: ${name}`);
  }
});

function runBuild(t, failures, fail7z = false) {
  const temporary = fs.mkdtempSync(path.join(os.tmpdir(), 'cb-windows-build-'));
  t.after(() => fs.rmSync(temporary, { recursive: true, force: true }));
  const project = path.join(temporary, 'app');
  fs.mkdirSync(path.join(project, 'build/windows/x64/runner/Release'), { recursive: true });
  const scripts = path.join(temporary, 'scripts');
  fs.mkdirSync(scripts);
  for (const name of ['fetch_llama_runtime.sh', 'fetch_aria2_runtime.sh', 'fetch_vr_textures.sh']) {
    fs.writeFileSync(path.join(scripts, name), 'exit 0\n');
  }
  const fixture = `
set -e
export PATH=/usr/bin:/bin:$PATH
cd ${shellQuote(temporary.replaceAll('\\', '/'))}
PROJECT_DIR="$PWD/app"
BUILD_DIR="$PROJECT_DIR/build"
SCRIPT_DIR="$PWD/scripts"
COUNTER="$PWD/count"
PACKAGED="$PWD/packaged"
CLOUD_DEFINES=()
print_info() { echo "$*"; }
print_warning() { echo "$*"; }
print_error() { echo "$*"; }
print_success() { echo "$*"; }
clean_build() { :; }
install_deps() { :; }
get_version_name() { echo 1.0.0; }
get_windows_version_code() { echo 1; }
sleep() { :; }
verify_windows_release_bundle() { :; }
zip() { touch "$PACKAGED"; }
python() { ${fail7z ? 'return 1' : 'touch "$PACKAGED.7z"'}; }
flutter() {
  local attempt=0
  if [ -f "$COUNTER" ]; then attempt=$(cat "$COUNTER"); fi
  attempt=$((attempt + 1))
  echo "$attempt" > "$COUNTER"
  case "$attempt" in
${failures.map((message, index) => `    ${index + 1}) echo ${shellQuote(message)}; return 1 ;;`).join('\n')}
  esac
  echo 'Build succeeded'
}
${buildFunction}
build_windows_portable
`;
  const fixturePath = path.join(temporary, 'fixture.sh');
  fs.writeFileSync(fixturePath, fixture);
  const result = spawnSync(bash, [fixturePath.replaceAll('\\', '/')], {
    encoding: 'utf8', timeout: 30_000,
  });
  assert.ifError(result.error);
  assert.ok(fs.existsSync(path.join(temporary, 'count')), result.stdout + result.stderr);
  return {
    status: result.status,
    output: result.stdout + result.stderr,
    attempts: Number(fs.readFileSync(path.join(temporary, 'count'), 'utf8')),
    packaged: fs.existsSync(path.join(temporary, 'packaged')),
    packaged7z: fs.existsSync(path.join(temporary, 'packaged.7z')),
  };
}

test('Flutter failure through tee stops before packaging', (t) => {
  const result = runBuild(t, ['Unable to generate build files']);
  assert.notEqual(result.status, 0, result.output);
  assert.equal(result.attempts, 1);
  assert.equal(result.packaged, false);
  assert.doesNotMatch(result.output, /Creating ZIP/);
});

test('failed CMake retry stops before packaging', (t) => {
  const result = runBuild(t, ['MSB3073 CMake failed', 'MSB3073 CMake failed again']);
  assert.notEqual(result.status, 0, result.output);
  assert.equal(result.attempts, 2);
  assert.equal(result.packaged, false);
});

test('successful CMake retry permits packaging', (t) => {
  const result = runBuild(t, ['MSB3073 CMake failed']);
  assert.equal(result.status, 0, result.output);
  assert.equal(result.attempts, 2);
  assert.equal(result.packaged, true);
});

test('successful initial build packages without retry', (t) => {
  const result = runBuild(t, []);
  assert.equal(result.status, 0, result.output);
  assert.equal(result.attempts, 1);
  assert.equal(result.packaged, true);
  assert.equal(result.packaged7z, true);
});

test('7z packaging failure fails the build after ZIP succeeds', (t) => {
  const result = runBuild(t, [], true);
  assert.notEqual(result.status, 0, result.output);
  assert.equal(result.packaged, true);
  assert.equal(result.packaged7z, false);
});

// Run the real CMake resolver against a tiny developer archive and loopback
// server, without building Flutter or downloading any external dependency.
async function createFfmpegFixture(t, responseFor) {
  const temporary = fs.mkdtempSync(path.join(os.tmpdir(), 'cb-ffmpeg-deps-'));
  t.after(() => fs.rmSync(temporary, { recursive: true, force: true }));
  const payload = path.join(temporary, 'payload');
  fs.mkdirSync(path.join(payload, 'ffmpeg/include/libavcodec'), { recursive: true });
  fs.mkdirSync(path.join(payload, 'ffmpeg/lib'), { recursive: true });
  fs.writeFileSync(path.join(payload, 'ffmpeg/include/libavcodec/avcodec.h'), 'fixture header\n');
  fs.writeFileSync(path.join(payload, 'ffmpeg/lib/avcodec.lib'), 'fixture library\n');
  const archive = path.join(temporary, 'fixture.zip');
  const packed = spawnSync('cmake', ['-E', 'tar', 'cf', archive, '--format=zip', 'ffmpeg'], {
    cwd: payload, encoding: 'utf8', timeout: 30_000,
  });
  assert.ifError(packed.error);
  assert.equal(packed.status, 0, packed.stdout + packed.stderr);
  const body = fs.readFileSync(archive);
  const digest = createHash('sha256').update(body).digest('hex');
  const requests = [];
  const server = createServer((request, response) => {
    requests.push({ url: request.url, headers: request.headers });
    const reply = responseFor(request, requests.length);
    response.writeHead(reply.status, { 'Content-Type': 'application/octet-stream' });
    response.end(reply.body ?? body);
  });
  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', resolve);
  });
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const baseUrl = `http://127.0.0.1:${server.address().port}`;
  const build = path.join(temporary, 'build');
  const driver = path.join(temporary, 'resolve.cmake');
  const dependencies = fileURLToPath(new URL('../../cb_file_manager/windows/cmake/dependencies.cmake', import.meta.url));
  fs.writeFileSync(driver, `
cmake_minimum_required(VERSION 3.14)
set(CMAKE_SOURCE_DIR "${temporary.replaceAll('\\', '/')}/source")
set(CMAKE_BINARY_DIR "${build.replaceAll('\\', '/')}")
include("${dependencies.replaceAll('\\', '/')}")
set(COOLBIRD_FFMPEG_DOWNLOAD_URL "${baseUrl}/primary")
set(COOLBIRD_FFMPEG_DOWNLOAD_FALLBACK_URL "${baseUrl}/fallback")
set(COOLBIRD_FFMPEG_SHA256 "${digest}")
coolbird_resolve_ffmpeg_dir(RESOLVED)
if(NOT EXISTS "\${RESOLVED}/include/libavcodec/avcodec.h"
    OR NOT EXISTS "\${RESOLVED}/lib/avcodec.lib")
  message(FATAL_ERROR "Invalid FFmpeg development archive: \${RESOLVED}")
endif()
`);
  return {
    requests,
    cachedArchive: path.join(build, `_deps/ffmpeg-${digest}.zip`),
    ready: path.join(build, `_deps/ffmpeg-${digest.slice(0, 12)}/.ready`),
    async run() {
      try {
        const result = await promisify(execFile)('cmake', ['-P', driver], {
          encoding: 'utf8', timeout: 30_000,
        });
        return { status: 0, output: result.stdout + result.stderr };
      } catch (error) {
        assert.equal(typeof error.code, 'number', error.message);
        return { status: error.code, output: error.stdout + error.stderr };
      }
    },
  };
}

test('FFmpeg primary download succeeds and verified cache avoids network', async (t) => {
  const fixture = await createFfmpegFixture(t, () => ({ status: 200 }));
  const first = await fixture.run();
  assert.equal(first.status, 0, first.output);
  assert.ok(fs.existsSync(fixture.ready));
  const second = await fixture.run();
  assert.equal(second.status, 0, second.output);
  assert.deepEqual(fixture.requests.map((request) => request.url), ['/primary']);
});

test('FFmpeg API fallback recovers from HTTP failure without failing CMake', async (t) => {
  const fixture = await createFfmpegFixture(t, (request) => request.url === '/primary'
    ? { status: 504, body: 'gateway timeout' } : { status: 200 });
  const result = await fixture.run();
  assert.equal(result.status, 0, result.output);
  assert.doesNotMatch(result.output, /CMake Error/);
  assert.deepEqual(fixture.requests.map((request) => request.url), ['/primary', '/fallback']);
  assert.equal(fixture.requests[1].headers.accept, 'application/octet-stream');
  assert.equal(fixture.requests[1].headers['user-agent'], 'CB-File-Hub-build');
});

test('FFmpeg retries when both endpoints fail transiently', async (t) => {
  const fixture = await createFfmpegFixture(t, (_request, count) => count <= 2
    ? { status: 503, body: 'temporary outage' } : { status: 200 });
  const result = await fixture.run();
  assert.equal(result.status, 0, result.output);
  assert.deepEqual(fixture.requests.map((request) => request.url), ['/primary', '/fallback', '/primary']);
});

test('FFmpeg checksum mismatch falls back before extracting', async (t) => {
  const fixture = await createFfmpegFixture(t, (request) => request.url === '/primary'
    ? { status: 200, body: 'invalid archive' } : { status: 200 });
  const result = await fixture.run();
  assert.equal(result.status, 0, result.output);
  assert.match(result.output, /SHA256\s+mismatch/);
  assert.deepEqual(fixture.requests.map((request) => request.url), ['/primary', '/fallback']);
  assert.ok(fs.existsSync(fixture.ready));
});

test('FFmpeg exhausted downloads remove corrupt responses and never mark ready', async (t) => {
  const fixture = await createFfmpegFixture(t, (request) => request.url === '/primary'
    ? { status: 504, body: 'gateway timeout' } : { status: 200, body: '{"asset":"metadata, not binary"}' });
  const result = await fixture.run();
  assert.notEqual(result.status, 0, result.output);
  assert.match(result.output, /Unable to download FFmpeg archive after multiple attempts/);
  assert.equal(fixture.requests.length, 6);
  assert.equal(fs.existsSync(fixture.cachedArchive), false);
  assert.equal(fs.existsSync(fixture.ready), false);
});

test('FFmpeg rejects corrupt cached archives without extracting or downloading', async (t) => {
  const fixture = await createFfmpegFixture(t, () => ({ status: 200 }));
  fs.mkdirSync(path.dirname(fixture.cachedArchive), { recursive: true });
  fs.writeFileSync(fixture.cachedArchive, 'corrupt cached archive');
  const result = await fixture.run();
  assert.notEqual(result.status, 0, result.output);
  assert.match(result.output, /Cached FFmpeg archive checksum mismatch/);
  assert.deepEqual(fixture.requests, []);
  assert.equal(fs.existsSync(fixture.ready), false);
});
