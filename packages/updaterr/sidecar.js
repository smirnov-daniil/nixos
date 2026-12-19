const fs = require('node:fs');
const path = require('node:path');
const A = require('./audio');

const { goblin, credited } = require('./policy');
const { execFileSync } = require('node:child_process');
const audioFiles = new Map();
const embedded = new Map();

function preferred(candidate) {
  if (candidate?.set) return !!candidate.parts?.length && candidate.parts.every(p => credited(p.title));
  return credited(candidate?.title);
}

function needed(settings, current, candidate) {
  if (!current) return false;
  if (current.tier < 2) return true;
  return settings.addGoblinTrack === true && !current.preferredAudio && (!candidate || preferred(candidate));
}

function destination(video, named) {
  return path.join(path.dirname(video), path.parse(video).name + (named ? '.Goblin.ru.mka' : '.ru.mka'));
}

function playable(file) {
  const stat = fs.lstatSync(file, { throwIfNoEntry: false, bigint: true });
  if (!stat?.isFile() || !stat.size) return false;
  const stamp = [stat.dev, stat.ino, stat.ctimeNs].join(':');
  if (audioFiles.has(stamp)) return audioFiles.get(stamp);
  let ok = false;
  try {
    const raw = execFileSync('ffprobe', ['-v', 'error', '-protocol_whitelist', 'file', '-of', 'json',
      '-show_entries', 'stream=codec_type,sample_rate,channels:stream_tags=language', '-i', file],
      { timeout: 5000, stdio: ['ignore', 'pipe', 'ignore'] });
    const streams = JSON.parse(raw).streams;
    ok = streams.some(s => s.codec_type === 'audio' && s.channels > 0 && Number(s.sample_rate) > 0
      && /^(ru|rus|und)$/i.test(s.tags?.language || 'und'))
      && !streams.some(s => s.codec_type === 'video');
  } catch {}
  if (audioFiles.size >= 4096) audioFiles.delete(audioFiles.keys().next().value);
  audioFiles.set(stamp, ok);
  return ok;
}

function present(video, named = false) {
  if (!video) return false;
  if (embedded.has(video) && fs.existsSync(video) && embedded.get(video) === original(video)) return true;
  const dir = path.dirname(video);
  const prefix = path.parse(video).name + '.';
  if (!fs.existsSync(dir)) return false;
  return fs.readdirSync(dir).some(name => {
    if (!name.startsWith(prefix)) return false;
    const suffix = name.slice(prefix.length);
    const match = /^(?:(goblin|гоблин|пучков|puchkov|3df_voice)\.)?(ru|rus|russian|рус)\.(mka|aac|ac3|eac3|dts|flac|mp3|m4a|ogg|opus|wav)$/iu.exec(suffix);
    return Boolean(match && (!named || goblin(match[1])) && playable(path.join(dir, name)));
  });
}

async function preflight(targets, candidate, staging) {
  const missing = new Set();
  for (const target of targets) {
    const identity = original(target.path);
    const named = preferred(candidate);
    if (present(target.path, named)) continue;
    const probe = await A.probe(target.path);
    if (probe.audio.some(a => a.lang === 'ru' && goblin(a.title))) embedded.set(target.path, identity);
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

module.exports = { preferred, needed, present, original, extract, preflight };
