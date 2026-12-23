#!/usr/bin/env node
// Stages the Windows release for Meta's Link PC-VR store (store/link-pcvr/README.md):
// copies the bundle without build leftovers, adds the VC++ runtime next to the
// exe, then checks what the store rejects.
//   node scripts/package_link_store.mjs <release dir> <output dir> [CRT dir]
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

export const LAUNCH_FILE = 'cb_file_hub.exe';

// "The app must not contain debugger symbolics or files" (VRC.PC.Security.3),
// plus the linker outputs CMake leaves next to the exe.
const LEFTOVER = /\.(pdb|ilk|exp|lib|map|obj)$/i;

// ANGLE's bundled zlib is a debug build (needs vcruntime140d.dll, which users
// do not have) and no other binary imports it.
const DEAD_FILES = new Set(['zlib.dll']);

// "copies of Oculus or Meta VR SDKs ... or libraries for other VR APIs and
// distribution platforms" (VRC.PC.Security.2).
const FOREIGN_LIBRARY = /^(openvr_api|steam_api(64)?|libovrplatform.*|libovrrt.*|epiconlineservices.*|eossdk.*|galaxy(64)?)\.dll$/i;

export const CRT_FILES = ['msvcp140.dll', 'msvcp140_1.dll', 'msvcp140_2.dll', 'vcruntime140.dll', 'vcruntime140_1.dll'];

const REQUIRED = [LAUNCH_FILE, 'flutter_windows.dll', 'data/app.so', 'openxr_loader.dll', 'libmpv-2.dll', ...CRT_FILES];

const MAX_BYTES = 1024 ** 3; // "should not be larger than 1 GB"

export const shouldShip = (relativePath) => {
  const name = path.basename(relativePath).toLowerCase();
  return !LEFTOVER.test(name) && !DEAD_FILES.has(name);
};

const listFiles = (dir) =>
  fs.readdirSync(dir, { recursive: true, withFileTypes: true })
    .filter((entry) => entry.isFile())
    .map((entry) => path.join(entry.parentPath, entry.name));

/** Problems that would fail the upload or the review; empty when it is ready. */
export function checkPackage(dir) {
  const problems = [];
  for (const file of REQUIRED) {
    if (!fs.existsSync(path.join(dir, file))) problems.push(`missing ${file}`);
  }
  let bytes = 0;
  for (const file of listFiles(dir)) {
    const relative = path.relative(dir, file).replaceAll('\\', '/');
    bytes += fs.statSync(file).size;
    if (!shouldShip(relative)) problems.push(`build leftover: ${relative}`);
    if (FOREIGN_LIBRARY.test(path.basename(file))) problems.push(`other platform's library: ${relative}`);
    // An import of the debug runtime means the file cannot load for users.
    if (/\.(dll|exe)$/i.test(file) && /(vcruntime140(_1)?d|msvcp140d|ucrtbased)\.dll/i.test(fs.readFileSync(file, 'latin1'))) {
      problems.push(`debug build: ${relative}`);
    }
  }
  if (bytes > MAX_BYTES) problems.push(`package is ${(bytes / 1024 ** 2).toFixed(0)} MB, over 1 GB`);
  return { problems, bytes };
}

const byVersion = (a, b) => a.localeCompare(b, 'en', { numeric: true });

/** The newest redistributable x64 CRT folder of the installed Visual Studio. */
export function findCrtDir(root = path.join(process.env.ProgramFiles ?? 'C:/Program Files', 'Microsoft Visual Studio')) {
  const subdirs = (dir) =>
    fs.existsSync(dir)
      ? fs.readdirSync(dir, { withFileTypes: true }).filter((e) => e.isDirectory()).map((e) => e.name)
      : [];
  const found = [];
  for (const year of subdirs(root)) {
    for (const edition of subdirs(path.join(root, year))) {
      const redist = path.join(root, year, edition, 'VC/Redist/MSVC');
      for (const version of subdirs(redist)) {
        for (const crt of subdirs(path.join(redist, version, 'x64'))) {
          if (/^Microsoft\.VC\d+\.CRT$/i.test(crt)) {
            found.push({ version, dir: path.join(redist, version, 'x64', crt) });
          }
        }
      }
    }
  }
  return found.sort((a, b) => byVersion(a.version, b.version)).at(-1)?.dir ?? null;
}

export function stage(releaseDir, outputDir, crtDir) {
  const source = path.resolve(releaseDir);
  const output = path.resolve(outputDir);
  if (!fs.existsSync(path.join(source, LAUNCH_FILE))) throw new Error(`No ${LAUNCH_FILE} in ${source}`);
  // The output is emptied first: only ever do that to an earlier package.
  if (fs.existsSync(output) && fs.readdirSync(output).length > 0 && !fs.existsSync(path.join(output, LAUNCH_FILE))) {
    throw new Error(`${output} is not empty and not an earlier package`);
  }
  if (!path.relative(output, source).startsWith('..') || !path.relative(source, output).startsWith('..')) {
    throw new Error('The release and output folders must not contain each other');
  }
  fs.rmSync(output, { recursive: true, force: true });
  for (const file of listFiles(source)) {
    const relative = path.relative(source, file);
    if (!shouldShip(relative)) continue;
    const target = path.join(output, relative);
    fs.mkdirSync(path.dirname(target), { recursive: true });
    fs.copyFileSync(file, target);
  }
  for (const file of CRT_FILES) fs.copyFileSync(path.join(crtDir, file), path.join(output, file));
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [releaseDir, outputDir, crtArgument] = process.argv.slice(2);
  if (!releaseDir || !outputDir) {
    console.error('Usage: package_link_store.mjs <release dir> <output dir> [CRT dir]');
    process.exit(2);
  }
  const crtDir = crtArgument ?? findCrtDir();
  if (!crtDir) {
    console.error('No Visual C++ redistributable folder found; pass it as the third argument');
    process.exit(1);
  }
  stage(releaseDir, outputDir, crtDir);
  const { problems, bytes } = checkPackage(outputDir);
  console.log(`VC++ runtime: ${crtDir}`);
  console.log(`Package: ${path.resolve(outputDir)} (${(bytes / 1024 ** 2).toFixed(0)} MB)`);
  for (const problem of problems) console.error(`FAIL ${problem}`);
  if (problems.length > 0) process.exit(1);
  console.log('Link PC-VR package check passed');
}
