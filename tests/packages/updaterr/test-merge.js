const assert = require('node:assert/strict');
const fs = require('node:fs');
const { execFileSync } = require('node:child_process');
const src = process.argv[2];
const { Merger } = require(src + '/merge');
const { Store } = require(src + '/store');
const { attachJobs } = require(src + '/jobs');
const { ArrClient } = require(src + '/arr');

async function test() {
  const { isDonor } = require(src + '/policy');
  const { QbitClient } = require(src + '/qbit');
  process.env.STAGING_DIR = '/downloads/updaterr';
  const torrent = { category: 'updaterr', save_path: '/downloads/updaterr/123456789a/donor', tags: 'updaterr, ujob-123456789a' };
  assert.ok(isDonor(torrent));
  assert.ok(!isDonor({ ...torrent, tags: 'updaterr' }));
  const qbit = new QbitClient({ url: 'http://127.0.0.1:1' });
  qbit.byHashes = async () => [{ ...torrent, save_path: '/downloads/radarr' }];
  await assert.rejects(qbit.delete('original'), /outside Updaterr/);
  const store = new Store('state');
  const ctx = { store, radarr: { languageObjs: codes => codes } };
  require(src + '/lang').configure({ primary: 'ru', secondary: 'en' });
  ctx.merger = new Merger(ctx);
  attachJobs(ctx);
  const c = { kind: 'merge', mergeLang: 'ru', guid: 'sample' };
  store.s.proposals.sample = { candidates: [c] };
  c.mergeLang = 'en';
  await assert.rejects(ctx.grab('sample', 0, { auto: true }), { status: 403 });
  c.mergeLang = 'ru';
  for (const kind of ['language', 'cutmatch', 'quality']) {
    c.kind = kind;
    await assert.rejects(ctx.grab('sample', 0, { manual: true }), { status: 403 });
  }
  const arr = new ArrClient('radarr', 'http://127.0.0.1:1', 'fixture');
  await assert.rejects(arr.grab('sample', 1), /Read-only Arr API/);
  await assert.rejects(arr.command({ name: 'ManualImport' }), /Read-only Arr API/);
  const { fileState } = require(src + '/library');
  const media = { path: 'original.mkv', fileId: 1, mediaInfo: { audioLanguages: 'eng' } };
  const job = { app: 'radarr', need: 'ru', dir: 'stage' };
  fs.linkSync(media.path, 'torrent.mkv');
  const before = fs.readFileSync(media.path);
  process.env.LIBRARY_ROOTS = '[]';
  await assert.rejects(ctx.merger.mergeOne(job, media, 'donor.mkv'), /outside/);
  process.env.LIBRARY_ROOTS = JSON.stringify([fs.realpathSync('.')]);
  assert.equal(fileState(media, 'en').tier, 1);
  const { preflight, present } = require(src + '/sidecar');
  await assert.rejects(preflight([{ path: 'donor.mkv' }], c, '.'), /No Russian audio/);
  fs.writeFileSync('original.rus.ac3', 'exists');
  assert.equal(present(media.path), true);
  await assert.rejects(preflight([media], c, '.'), /No Russian audio/);
  fs.unlinkSync('original.rus.ac3');
  fs.writeFileSync('original.ru.srt', 'subtitles');
  assert.equal(present(media.path), false);
  const result = await ctx.merger.mergeOne(job, media, 'donor.mkv');
  assert.equal(result.out, 'original.ru.mka');
  assert.equal(result.added.lang, 'ru');
  const tracks = JSON.parse(execFileSync('mkvmerge', ['-J', result.out])).tracks;
  assert.deepEqual(tracks.map(t => [t.type, t.properties.language]), [['audio', 'rus']]);
  assert.equal(fileState(media, 'en').tier, 3);
  assert.equal(fs.statSync(media.path).ino, fs.statSync('torrent.mkv').ino);
  assert.deepEqual(fs.readFileSync('torrent.mkv'), before);
  const saved = fs.readFileSync(result.out);
  assert.ok((await ctx.merger.mergeOne(job, media, 'donor.mkv')).skipped);
  assert.deepEqual(fs.readFileSync(result.out), saved);
  ctx.radarr.get = async () => ({ movieFile: media });
  assert.deepEqual(await ctx.merger.targets(job), []);
  ctx.sonarr = { get: async route => route === '/episode'
    ? [{ seasonNumber: 1, hasFile: true, episodeFileId: 1 }]
    : [{ ...media, id: 1 }] };
  assert.deepEqual(await ctx.merger.targets({ app: 'sonarr', need: 'ru', season: 1 }), []);
  const candidate = { title: 'AVO [Пучков]', size: 1024 };
  const upgrade = { ...job, candidate, dir: 'stage2' };
  const targets = await ctx.merger.targets(upgrade);
  assert.equal(targets.length, 1);
  await preflight(targets, candidate, '.');
  await assert.rejects(ctx.merger.mergeOne(upgrade, media, 'donor.mkv'), /Unconfirmed/);
  execFileSync('ffmpeg', ['-v', 'error', '-i', 'donor.mkv', '-map', '0', '-c', 'copy', '-metadata:s:a:0', 'title=Пучков', 'preferred.mkv']);
  const addition = await ctx.merger.mergeOne(upgrade, media, 'preferred.mkv');
  assert.equal(addition.out, 'original.Goblin.ru.mka');
  assert.deepEqual(fs.readFileSync(result.out), saved);
  assert.deepEqual(fs.readFileSync(media.path), before);
  assert.equal(fileState(media, 'en').preferredAudio, true);
  assert.deepEqual(await ctx.merger.targets(upgrade), []);
  assert.ok((await ctx.merger.mergeOne(upgrade, media, 'preferred.mkv')).skipped);
  fs.linkSync(media.path, 'episode.mkv');
  execFileSync('ffmpeg', ['-v', 'error', '-i', 'donor.mkv', '-af', 'adelay=500:all=1', '-c:a', 'flac', '-vn', 'delayed.mka']);
  const episode = await ctx.merger.mergeOne({ ...job, app: 'sonarr' }, { path: 'episode.mkv', fileId: 2 }, 'delayed.mka');
  assert.ok(Math.abs(episode.offsetMs + 500) < 80);
  assert.ok(Math.abs(episode.verifyMs) <= 80);
  fs.linkSync(media.path, 'movie.mkv');
  const movieFile = { ...media, id: 8, path: 'movie.mkv' };
  ctx.radarr.get = async () => ({ movieFile });
  ctx.qbit = { files: async () => [{ priority: 1, name: 'donor.mkv', size: 1 }], deleteTags: async () => {} };
  ctx.seeding = { release: async () => 'kept' };
  ctx.notify = { download: async () => {} };
  store.s.items.movie = { app: 'radarr', arrId: 7, origLang: 'en' };
  const download = { ...job, itemKey: 'movie', prev: { tier: 1 }, savePath: '.', active: true };
  await ctx.merger.process(download);
  assert.equal(download.state, 'importing');
  await ctx.merger.checkImport(download);
  assert.equal(download.state, 'done');
  assert.equal(download.result.tier, 3);
  assert.ok(fs.existsSync('movie.ru.mka'));
  assert.deepEqual(fs.readFileSync('movie.mkv'), before);
  assert.equal(fs.statSync('movie.mkv').ino, fs.statSync('torrent.mkv').ino);
}

test().catch(error => { console.error(error); process.exitCode = 1; });

const voices = require(src + '/policy');
for (const name of ['Гоблин', 'Голбин', 'Д. Пучков', 'Пучкова', 'Goblin', 'PUCHKOV']) {
  assert(voices.goblin('Перевод [' + name + ']'));
}
assert(!voices.goblin('Гоблины'));
const ordinary = { lang: 'ru', from: 'tag', title: 'Дубляж' };
const preferred = { ...ordinary, title: 'Гоблин' };
assert.equal(voices.voiceTrack([ordinary, preferred], 'ru'), preferred);
assert.equal(voices.voiceTrack([ordinary, { ...preferred, lang: 'en' }], 'ru'), ordinary);
assert.equal(voices.voiceTrack([preferred], 'ja'), undefined);
