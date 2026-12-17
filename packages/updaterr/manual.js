const fs = require('node:fs');
const path = require('node:path');

function configure(settings, env) {
  Object.assign(settings, {
    language: 'ru', secondLanguage: 'en', extraLanguages: '',
    autoGrab: 'off', autoWatchNew: 'off', firstGrab: false,
    mergeOnly: true, mergeEnabled: true, mergePrimaryDefault: true,
    qualityUpgrades: false, retryOnStall: false, verifySpeech: false,
    qbitStopStalled: false, qbitRemoveImported: false, forceImport: false,
    backupDeleteVerified: false, maxBackupGB: 0, keepBackupDays: 30,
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
  return /^\/api\/(sync|check-all|items\/[^/]+\/(check|ignore)|proposals\/[^/]+\/(grab\/[^/]+|reject)|downloads\/[^/]+\/cancel|backups\/[^/]+\/(verify|keep)|notifications\/(read|clear))$/.test(pathname);
}

module.exports = { configure, allowed };
