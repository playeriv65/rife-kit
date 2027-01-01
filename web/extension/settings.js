// What RIFE Kit keeps, for the pages with videos, the popup and the service worker
import { files } from './files.js';

const NAME = 'rife-kit'; // as JSON (app/lib/start_web.dart)

const read = (text) => JSON.parse(text ?? '{}');
// The extension may start before the home page. Change only stored levels, never names of files or sites.
// A choice of the whole picture follows the video. A measurement has a known size.
const renamed = (level, lines = 'full') => {
  const old = /^([1-9]\d{0,4}|all)\/([34])$/.exec(level);
  return old ? `${old[1] === 'all' ? lines : old[1]}-${+old[2] + 1}` : level;
};
const presets = ['smooth', 'balanced', 'quality'];
export async function kept() {
  const text = (await chrome.storage.local.get(NAME))[NAME];
  const settings = read(text);
  if (!files.levels) return settings; // On Android the app has already checked the choice.
  const { level } = settings;
  const valid = (name) => presets.includes(name) || files.levels.includes(name);
  if ((level === undefined || valid(level)) && !/\/[34]"/.test(text)) return settings;

  const before = JSON.stringify(settings);
  if (level !== undefined) {
    const name = renamed(level);
    settings.level = valid(name) ? name : 'balanced';
  }
  for (const test of Object.values(settings.speed ?? {})) {
    for (const result of [test, test?.now, test?.before]) {
      for (const { lines, items, presets: choices } of result?.sizes ?? []) {
        for (const item of items ?? []) item.level = renamed(item.level, lines);
        for (const choice of choices ?? []) for (const key of presets) if (key in choice) choice[key] = renamed(choice[key], lines);
      }
    }
  }
  for (const sent of Object.values(settings.sentSpeeds ?? {})) {
    if (sent?.levels) sent.levels = Object.fromEntries(Object.entries(sent.levels).map(([level, ms]) => [renamed(level, 1080), ms]));
  }
  const after = JSON.stringify(settings);
  if (after !== before) await chrome.storage.local.set({ [NAME]: after });
  return settings;
}
export const change = async (values) => chrome.storage.local.set({ [NAME]: JSON.stringify({ ...(await kept()), ...values }) });
export const onChange = (told) => chrome.storage.local.onChanged.addListener(({ [NAME]: all }) => all && void told(read(all.newValue), read(all.oldValue)));

// `sites` of these settings: by host, on whose pages videos get new frames by themselves, the addresses that this needs: that of the page and that of the frame with the video
export const address = (url) => {
  const { protocol, hostname } = new URL(url);
  return `${protocol}//${hostname}/*`;
};

// What new frames took on this device (Times in src/player.ts), by GPU, browser, size of the video and version of the extension; the newest ones
const TIMES = 'rife-times';
const MOST = 30;
async function timed() {
  const all = (await chrome.storage.local.get(TIMES))[TIMES] ?? {};
  let changed = false;
  for (const [name, time] of Object.entries(all)) {
    const size = / (\d+)x(\d+)(?: HDR)?$/.exec(name);
    const level = renamed(time.level, size ? Math.min(+size[1], +size[2]) : undefined);
    if (level !== time.level) {
      time.level = level;
      changed = true;
    }
  }
  if (changed) await chrome.storage.local.set({ [TIMES]: all });
  return all;
}
const key = (of) => `${chrome.runtime.getManifest().version} ${of}`;
export const times = {
  get: async (of) => (await timed())[key(of)],
  async keep(of, value) {
    const all = Object.entries({ ...(await timed()), [key(of)]: value }); // the storage has them by name, not by time
    await chrome.storage.local.set({ [TIMES]: Object.fromEntries(all.sort(([, a], [, b]) => b.at - a.at).slice(0, MOST)) });
  },
};
