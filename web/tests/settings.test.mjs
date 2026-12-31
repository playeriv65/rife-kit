import assert from 'node:assert/strict';
import { test } from 'node:test';

const stored = {
  'rife-kit': JSON.stringify({ level: '720/4', speed: { gpu: { sizes: [{ items: [{ level: 'all/4' }] }] } } }),
  'rife-times': { '1 gpu': { level: '360/3', alone: [2] } },
};
globalThis.chrome = {
  runtime: { getManifest: () => ({ version: '1' }) },
  storage: { local: { get: async (name) => ({ [name]: stored[name] }) } },
};
const { kept, times } = await import('../extension/settings.js');

test('levels that were kept by their old names are read by the new ones', async () => {
  assert.deepEqual(await kept(), { level: '720-5', speed: { gpu: { sizes: [{ items: [{ level: 'full-5' }] }] } } });
  assert.deepEqual(await times.get('gpu'), { level: '360-4', alone: [2] });
});
