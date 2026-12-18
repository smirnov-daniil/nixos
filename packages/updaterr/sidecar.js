const fs = require('node:fs');
const path = require('node:path');
const A = require('./audio');

const { goblin } = require('./policy');

function preferred(candidate) {
  if (candidate?.set) return !!candidate.parts?.length && candidate.parts.every(p => goblin(p.title));
  return goblin(candidate?.title);
}

function destination(video, named) {
  return path.join(path.dirname(video), path.parse(video).name + (named ? '.Goblin.ru.mka' : '.ru.mka'));
}

function present(video, named = false) {
  if (!video) return false;
  const dir = path.dirname(video);
  const prefix = path.parse(video).name.toLowerCase() + '.';
  if (!fs.existsSync(dir)) return false;
  return fs.readdirSync(dir).some(name => {
    const lower = name.toLowerCase();
    if (!lower.startsWith(prefix) || !/\.(mka|aac|ac3|eac3|dts|flac|mp3|m4a|ogg|opus|wav)$/.test(lower)) return false;
    if (!/(^|[. _-])(ru|rus|russian|рус)([. _-]|$)/.test(lower.slice(prefix.length))) return false;
    if (named && !goblin(lower.slice(prefix.length))) return false;
    const stat = fs.lstatSync(path.join(dir, name), { throwIfNoEntry: false });
    return Boolean(stat?.isFile() && stat.size);
  });
}

async function preflight(targets, candidate, staging) {
  const missing = new Set();
  for (const target of targets) {
    original(target.path);
    const named = preferred(candidate);
    if (present(target.path, named)) continue;
    const probe = await A.probe(target.path);
    if (!probe.video || !probe.audio.length || probe.audio.some(a => a.lang === 'ru' && (!named || goblin(a.title)))) continue;
    fs.accessSync(path.dirname(target.path), fs.constants.W_OK);
    missing.add(target);
  }
  if (!missing.size) throw new Error('No Russian audio needed');
  if (candidate.set) {
    const episodes = new Set([...missing].flatMap(t => t.episodeNumbers));
    if (candidate.parts.some(part => !part.episodes.some(n => episodes.has(n)))) {
      throw new Error('Episode list changed, refresh the proposal');
    }
  }
  const free = fs.statfsSync(staging);
  if (!(candidate.size > 0) || free.bavail * free.bsize < candidate.size * 2 + 2 * 1024 ** 3) {
    throw new Error('Unknown download size or insufficient free space');
  }
}

function original(video) {
  const full = fs.realpathSync(video);
  const roots = JSON.parse(process.env.LIBRARY_ROOTS);
  if (full !== path.resolve(video) || !roots.some(root => full.startsWith(root + '/'))) {
    throw new Error('Video outside the configured libraries');
  }
  const stat = fs.statSync(full, { bigint: true });
  if (!stat.isFile()) throw new Error('Invalid video');
  return [stat.dev, stat.ino, stat.ctimeNs].join(':');
}

async function extract({ t, tp, donorPath, track, ref, sync, out, name, need, via, direct, notes }, identity) {
  if (need !== 'ru') throw new Error('Only Russian sidecars are enabled');
  const shift = Math.round(sync.offsetMs);
  const filter = shift > 0 ? 'adelay=' + shift + ':all=1' : 'atrim=start=' + (-shift / 1000) + ',asetpts=PTS-STARTPTS';
  const codec = shift === 0 ? ['-c:a', 'copy'] : ['-af', filter, '-c:a', 'flac'];
  const label = require('./policy').goblin(track.title) ? ['-metadata:s:a:0', 'title=Гоблин (Дмитрий Пучков)'] : [];
  await A.run('ffmpeg', ['-nostdin', '-v', 'error', '-n', '-i', donorPath, '-map', '0:' + track.index,
    '-map_metadata', '-1', '-map_chapters', '-1', ...codec, '-metadata:s:a:0', 'language=rus', ...label, out], { timeoutMs: 3600000 });
  const op = await A.probe(out);
  const audio = op.audio[0];
  if (op.video || op.audio.length !== 1 || audio.lang !== 'ru' || op.duration < tp.duration - 2) {
    throw new Error('Invalid or incomplete Russian audio');
  }
  const stream = (p, a) => ({ file: p.file, duration: p.duration, startTime: p.startTime, stream: a.index });
  const verify = await A.checkSync(stream(tp, ref), stream(op, audio), A.verifyOpts(sync, { maxOffsetSec: 5, anchors: 6, minValid: 4 }));
  if (!verify.ok || Math.abs(verify.offsetMs) > 80) throw new Error('External audio is out of sync');
  const named = goblin(track.title);
  if (present(t.path, named)) throw new Error('Russian audio appeared during processing');
  const dest = destination(t.path, named);
  const dir = fs.mkdtempSync(path.join(path.dirname(dest), '.updaterr-'));
  const temp = path.join(dir, 'audio');
  try {
    fs.copyFileSync(out, temp, fs.constants.COPYFILE_FICLONE | fs.constants.COPYFILE_EXCL);
    fs.chmodSync(temp, 0o640);
    if (original(t.path) !== identity) throw new Error('Video changed during processing');
    fs.linkSync(temp, dest);
  } finally {
    fs.rmSync(temp, { force: true });
    fs.rmdirSync(dir);
  }
  return {
    target: name, out: dest, outSize: op.size, offsetMs: shift, via, direct, matched: sync.matched,
    verifyMs: verify.offsetMs, langNote: notes.join(' · ') || null, fileId: t.fileId, episodeIds: t.episodeIds,
    path: t.path, added: { lang: need, codec: audio.codec, channels: audio.channels },
  };
}

module.exports = { preferred, present, original, extract, preflight };
