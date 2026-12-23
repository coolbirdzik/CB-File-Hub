// Limits: https://developers.meta.com/vr/resources/publish-app-metadata/
// Image sizes: https://developers.meta.com/vr/resources/asset-guidelines/
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';

const store = path.resolve(import.meta.dirname, '../../store');
const length = (text) => [...text].length;

for (const kit of ['horizon', 'link-pcvr']) {
  test(`${kit} metadata fits Meta's limits`, () => {
    const metadata = JSON.parse(fs.readFileSync(path.join(store, kit, 'metadata.json'), 'utf8'));
    assert.ok(metadata.locales.en, 'English is required');
    for (const [locale, copy] of Object.entries(metadata.locales)) {
      for (const [field, max] of [['name', 40], ['shortDescription', 500], ['longDescription', 1500]]) {
        const size = length(copy[field].trim());
        assert.ok(size > 0 && size <= max, `${locale}.${field}: ${size}/${max} characters`);
      }
      assert.ok(copy.keywords.length >= 1 && copy.keywords.length <= 5, `${locale}: 1-5 keywords`);
    }
    assert.equal(metadata.categorization.category, 'Apps');
    assert.ok(metadata.categorization.genres.length <= 3, 'at most three genres');
    for (const field of ['website', 'privacyPolicy']) assert.match(metadata.details[field], /^https:\/\//);
  });
}

// PNG colour type 2 = RGB without alpha, 6 = RGBA.
const images = {
  'hero_cover.png': [3000, 900, 2],
  'cover_landscape.png': [2560, 1440, 2],
  'cover_square.png': [1440, 1440, 2],
  'cover_portrait.png': [1008, 1440, 2],
  'mini_landscape.png': [1080, 360, 2],
  'icon.png': [512, 512, 2],
  'icon_background.png': [512, 512, 2],
  'icon_foreground.png': [512, 512, 6],
  'logo.png': [null, null, 6],
};

for (const [file, [width, height, colorType]] of Object.entries(images)) {
  test(`meta-assets/${file} has the size and format Meta asks for`, () => {
    const png = fs.readFileSync(path.join(store, 'meta-assets', file));
    const actual = [png.readUInt32BE(16), png.readUInt32BE(20)];
    if (width) assert.deepEqual(actual, [width, height]);
    else assert.ok(actual[0] <= 9000 && actual[1] <= 1440);
    assert.equal(png[25], colorType, 'PNG colour type');
  });
}
