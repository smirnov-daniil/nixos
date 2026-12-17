const fs = require('node:fs');
const path = require('node:path');

function configure(settings, env) {
  Object.assign(settings, {
    language: 'ru', secondLanguage: 'en', extraLanguages: '',
    autoGrab: 'any', autoMinSeeders: 3, autoWatchNew: 'off', firstGrab: false,
    mergeOnly: true, mergeEnabled: true, mergePrimaryDefault: true,
    qualityUpgrades: false, retryOnStall: false, verifySpeech: false,
    qbitStopStalled: false, qbitRemoveImported: false, forceImport: false,
    mergeDeleteDonor: true,
    stagingDir: env.STAGING_DIR, stagingDirRadarr: '', stagingDirSonarr: '',
    updateCheck: false, useGpu: false,
  });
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
