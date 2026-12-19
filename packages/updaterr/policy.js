const fs = require('node:fs');
const path = require('node:path');

function configure(settings, env) {
  const policy = JSON.parse(fs.readFileSync(env.UPDATERR_POLICY, 'utf8'));
  Object.assign(settings, policy, { stagingDir: env.STAGING_DIR });
  const file = path.join(env.CREDENTIALS_DIRECTORY, 'updaterr-qbit');
  const { username, password } = JSON.parse(fs.readFileSync(file, 'utf8'));
  if (!username || !password) throw new Error('Missing qBittorrent login');
  return { url: env.QBIT_URL, username, password };
}

function allowed(method, pathname) {
  if (method === 'GET') return true;
  if (method !== 'POST') return false;
  return /^\/api\/(sync|check-all|items\/[^/]+\/(check|ignore)|proposals\/[^/]+\/(grab\/[^/]+|reject)|downloads\/[^/]+\/cancel|notifications\/(read|clear))$/.test(pathname);
}

function isDonor(torrent) {
  if (torrent.category !== 'updaterr' || !torrent.save_path) return false;
  const dir = path.relative(process.env.STAGING_DIR, torrent.save_path);
  const match = /^([a-f0-9]{10})\/donor(?:\/\d+)?$/.exec(dir);
  const tags = (torrent.tags || '').split(',').map(tag => tag.trim());
  return Boolean(match && tags.includes('updaterr') && tags.includes('ujob-' + match[1]));
}

module.exports = { configure, allowed, isDonor };

function goblin(title) {
  return /(?:^|[^\p{L}\p{N}])(?:гоблин[а]?|голбин[а]?|пучков[а]?|goblin|golbin|puchkov)(?![\p{L}\p{N}])/iu.test(title || '');
}

function credited(title) {
  const credits = (title || '').match(/\[[^\]]+\]|\([^)]+\)|\{[^}]+\}|(?:avo|перевод|озвучка)[. :_-]+[\p{L}. ]{3,32}/giu);
  return Boolean(credits?.some(goblin));
}

function voiceOrder(a, b) {
  return Number(credited(b.title)) - Number(credited(a.title));
}

function voiceTrack(audio, need) {
  const available = audio.filter(a => a.lang === need);
  if (need === 'ru') {
    const named = available.filter(a => goblin(a.title));
    if (named.length) return named.find(a => a.from === 'tag') || named[0];
  }
  return available.find(a => a.from === 'tag') || available[0];
}

Object.assign(module.exports, { goblin, credited, voiceOrder, voiceTrack });
