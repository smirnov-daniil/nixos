const assert = require('node:assert/strict');
const fs = require('node:fs');
const { execFileSync } = require('node:child_process');
const src = process.argv[2];
const { Merger, backupOriginal } = require(src + '/merge');
const { Store } = require(src + '/store');
const { attachJobs } = require(src + '/jobs');
const { ArrClient } = require(src + '/arr');

async function test() {
  const store = new Store('state');
  const ctx = { store, radarr: { languageObjs: codes => codes } };
  require(src + '/lang').configure({ primary: 'ru', secondary: 'en' });
  ctx.merger = new Merger(ctx);
  attachJobs(ctx);
  const c = { kind: 'merge', mergeLang: 'ru', guid: 'sample' };
  store.s.proposals.sample = { candidates: [c] };
  await assert.rejects(ctx.grab('sample', 0, { auto: true }), { status: 403 });
  for (const kind of ['language', 'cutmatch', 'quality']) {
    c.kind = kind;
    await assert.rejects(ctx.grab('sample', 0, { manual: true }), { status: 403 });
  }
  const arr = new ArrClient('radarr', 'http://127.0.0.1:1', 'fixture');
  await assert.rejects(arr.grab('sample', 1), /Only manual imports/);
  const media = { path: 'original.mkv', fileId: 1 };
  const job = { app: 'radarr', need: 'ru', dir: 'stage' };
  const result = await ctx.merger.mergeOne(job, media, 'donor.mkv');
  assert.equal(result.added.lang, 'ru');
  const video = file => execFileSync('ffmpeg', ['-v', 'error', '-i', file, '-map', '0:v', '-c', 'copy', '-f', 'hash', '-']);
  assert.deepEqual(video(result.out), video(media.path));
  const tracks = JSON.parse(execFileSync('mkvmerge', ['-J', result.out])).tracks;
  assert.deepEqual(tracks.filter(t => t.type === 'audio').map(t => [t.properties.language, t.properties.default_track]), [['eng', false], ['rus', true]]);
  fs.linkSync(media.path, 'torrent.mkv');
  assert.equal(backupOriginal(media.path, 'backup'), 'hardlink');
  assert.equal(fs.statSync('backup/original.mkv').ino, fs.statSync('torrent.mkv').ino);
  assert.notEqual(fs.statSync(result.out).ino, fs.statSync('torrent.mkv').ino);
  assert.deepEqual(fs.readFileSync('backup/original.mkv'), fs.readFileSync(media.path));
  const link = fs.linkSync;
  try {
    fs.linkSync = () => { throw Object.assign(new Error('cross-device'), { code: 'EXDEV' }); };
    assert.equal(backupOriginal(media.path, 'snapshot'), 'kopie');
    assert.deepEqual(fs.readFileSync('snapshot/original.mkv'), fs.readFileSync(media.path));
    fs.writeFileSync('snapshot/original.mkv', 'existing');
    assert.throws(() => backupOriginal(media.path, 'snapshot'));
    assert.equal(fs.readFileSync('snapshot/original.mkv', 'utf8'), 'existing');
  } finally {
    fs.linkSync = link;
  }
}

test().catch(error => { console.error(error); process.exitCode = 1; });
