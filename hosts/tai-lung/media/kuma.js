const { io } = require(process.argv[2]);
const fs = require('node:fs');
const { username, password, token, setup } = JSON.parse(fs.readFileSync(0, 'utf8'));
const base = 'http://127.0.0.1:3001';
const socket = io(base, { extraHeaders: { Origin: base }, reconnection: false });
const checks = {
  Jellyfin: [8096, '/health'],
  Navidrome: [4533, '/ping'],
  Feishin: [4534, '/'],
  Updaterr: [5290, '/api/health'],
  Scrutiny: [8085, '/'],
  Jellystat: [3003, '/'],
  Radarr: [7878, '/ping'],
  Sonarr: [8989, '/ping'],
  Lidarr: [8686, '/ping'],
  Prowlarr: [9696, '/ping'],
  Seerr: [5055, '/api/v1/status'],
  Bazarr: [6767],
  qBittorrent: [8888],
};
let current;
socket.on('monitorList', list => { current = Object.values(list); });
const call = async (name, ...args) => {
  const result = await socket.timeout(15000).emitWithAck(name, ...args);
  if (!result?.ok) throw new Error(name + ' failed');
};
async function sync() {
  if (setup) await call('setup', username, password);
  await call('login', { username, password, token });
  await call('getMonitorList');
  if (!current) throw new Error('No monitor list');
  for (const [service, [port, path]] of Object.entries(checks)) {
    const name = 'Tai Lung / ' + service;
    if (current.some(m => m.name === name)) continue;
    await call('add', {
      name, type: path ? 'http' : 'port', hostname: '127.0.0.1', port,
      url: 'http://127.0.0.1:' + port + (path || '/'), method: 'GET',
      interval: 120, retryInterval: 30, maxretries: 2, timeout: 15,
      notificationIDList: {}, accepted_statuscodes: ['200-299'], conditions: [],
    });
  }
  await call('getMonitorList');
  for (const key of Object.keys(checks)) {
    if (current.filter(m => m.name === 'Tai Lung / ' + key).length !== 1) throw new Error('Monitor count mismatch');
  }
  console.log('Verified monitors', Object.keys(checks).length);
}
sync().catch(err => {
  console.error('Uptime Kuma', err.message);
  process.exitCode = 1;
}).finally(() => socket.close());
