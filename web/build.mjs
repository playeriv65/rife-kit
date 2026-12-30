// Builds dist/: the package of the engine (../engine/npm, tools/engine.py) with our TypeScript of src/ beside it, as one folder of modules that find each other by `./name.js`.
// Ours names the engine as other programs do, `rife.cpp/player`, and has nothing but what that package offers.
import { execFileSync } from 'node:child_process';
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const web = import.meta.dirname;
const root = join(web, '..');
const dist = join(web, 'dist');
const engine = join(root, 'engine/npm');
if (!existsSync(engine)) throw new Error('the engine is missing: python tools/engine.py get');

// What the extension says in pages with the words of RIFE Kit (src/words.ts)
const TEXTS = [
  ...['smoothPreset', 'balanced', 'quality', 'byHand', 'levelLines', 'levelAll', 'fourBlocks', 'fiveBlocks', 'rateChange', 'tooSlow', 'preparing', 'compiling'],
  ...['enough', 'notSmooth', 'errorNotReadable', 'errorNoWebGpu', 'settings', 'ofMilliseconds', 'measure'],
  ...[
    'framesPerSecond',
    'perNewFrame',
    'newFrames',
    'perSecond',
    'level',
    'missedFrames',
    'video',
    'milliseconds',
    'lateBecause',
    'behindFilm',
    'ownThread',
    'pageThread',
  ],
  'sendReport',
];
function labels() {
  const of = (language) => {
    const all = JSON.parse(readFileSync(join(root, `app/lib/l10n/intl_${language}.arb`), 'utf8'));
    const missing = TEXTS.find((name) => !all[name]);
    if (missing) throw new Error(`app/lib/l10n has no ${missing}`);
    return TEXTS.map((name) => [name, all[name]]);
  };
  const both = Object.fromEntries(['en', 'zh'].map((language) => [language, Object.fromEntries(of(language))]));
  const icon = readFileSync(join(root, 'app/icon/icon.svg'), 'utf8').trim();
  writeFileSync(join(dist, 'labels.js'), `export const labels = ${JSON.stringify(both)};\nexport const icon = ${JSON.stringify(icon)};\n`);
}

rmSync(dist, { recursive: true, force: true });
mkdirSync(dist);
labels();
execFileSync(process.execPath, [join(web, 'node_modules/typescript/bin/tsc'), '-p', web], { stdio: 'inherit' });

const { exports } = JSON.parse(readFileSync(join(engine, 'package.json'), 'utf8'));
for (const file of readdirSync(dist)) {
  const text = readFileSync(join(dist, file), 'utf8');
  const beside = text.replace(/((?:from |import\()['"])rife\.cpp\/(\w+)(['"])/g, (_, before, name, after) => {
    const entry = exports[`./${name}`]?.default;
    if (!entry) throw new Error(`${file}: the package of the engine has no rife.cpp/${name}`);
    return before + entry.replace('./dist/', './') + after;
  });
  writeFileSync(join(dist, file), beside);
}

const OTHERS = /^(index|between)\.js$|\.(ts|map)$/; // what we do not use, and what only editors read
for (const file of readdirSync(join(engine, 'dist')).filter((file) => !OTHERS.test(file) && !file.endsWith('.json'))) {
  if (existsSync(join(dist, file))) throw new Error(`the engine has a ${file} too`);
  const kernels = `${file.slice(0, -3)}.json`;
  if (!existsSync(join(engine, 'dist', kernels))) {
    copyFileSync(join(engine, 'dist', file), join(dist, file));
    continue;
  }
  // The kernels go into the module that reads them: the page of others that a script of ours runs in may forbid it to fetch anything
  const text = readFileSync(join(engine, 'dist', file), 'utf8');
  const fetched = `await fetch(new URL('./${kernels}', import.meta.url))`;
  if (!text.includes(fetched)) throw new Error(`${file} of the engine no longer reads ${kernels} as before`);
  writeFileSync(
    join(dist, file),
    text.replace(fetched, () => `new Response(${JSON.stringify(readFileSync(join(engine, 'dist', kernels), 'utf8'))})`),
  );
}
