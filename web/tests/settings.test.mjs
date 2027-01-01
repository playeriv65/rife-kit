import assert from 'node:assert/strict';
import { test } from 'node:test';
import { files } from '../extension/files.js';
import { kept, times } from '../extension/settings.js';

function storage(settings, measured = {}) {
  files.levels = ['360-4', '720-4', '720-5', 'full-5'];
  const stored = { 'rife-kit': JSON.stringify(settings), 'rife-times': measured };
  const writes = [];
  const local = {
    get: async (name) => ({ [name]: structuredClone(stored[name]) }),
    set: async (values) => {
      writes.push(...Object.keys(values));
      Object.assign(stored, values);
    },
  };
  globalThis.chrome = { runtime: { getManifest: () => ({ version: '1' }) }, storage: { local } };
  return { stored, writes };
}

test('a page can start before the home page and saves the new names only once', async () => {
  const sizes = [{ lines: 1080, items: [{ level: 'all/4' }], presets: [{ fps: 60, balanced: '720/3' }] }];
  const recent = ['720/4', 'all/4'];
  const sentSpeeds = { gpu: { levels: { '720/3': 5 } } };
  const { stored, writes } = storage(
    { level: '720/4', speed: { gpu: { sizes }, other: null }, recent, sentSpeeds },
    { '1 gpu': { level: '360/3', alone: [2] }, '1 gpu 800x1920 HDR': { level: 'all/4' } },
  );

  const settings = await kept();
  assert.equal(settings.level, '720-5');
  assert.deepEqual(settings.speed.gpu.sizes, [{ lines: 1080, items: [{ level: '1080-5' }], presets: [{ fps: 60, balanced: '720-4' }] }]);
  assert.deepEqual(settings.recent, recent);
  assert.deepEqual(settings.sentSpeeds.gpu.levels, { '720-4': 5 });
  assert.equal((await times.get('gpu 800x1920 HDR')).level, '800-5');
  assert.deepEqual(await times.get('gpu'), { level: '360-4', alone: [2] });
  assert.deepEqual(JSON.parse(stored['rife-kit']), settings);
  assert.equal(stored['rife-times']['1 gpu'].level, '360-4');
  await kept();
  await times.get('gpu');
  assert.deepEqual(writes, ['rife-kit', 'rife-times']);
});

test('an unknown choice uses the device preset and a whole picture still follows the video size', async () => {
  for (const [level, expected] of [
    ['no-such-level', 'balanced'],
    ['720/9', 'balanced'],
    ['9999-5', 'balanced'],
    ['all/4', 'full-5'],
    ['quality', 'quality'],
  ]) {
    const { stored } = storage({ level });
    assert.equal((await kept()).level, expected);
    assert.equal(JSON.parse(stored['rife-kit']).level, expected);
  }
});
