const { io } = require(process.argv[2]);
const fs = require('node:fs');
const { username, password, token, setup } = JSON.parse(fs.readFileSync(0, 'utf8'));
const { label, port, checks } = JSON.parse(fs.readFileSync(process.env.KUMA_MONITORS, 'utf8'));
const base = 'http://127.0.0.1:' + port;
const socket = io(base, { extraHeaders: { Origin: base }, reconnection: false });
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
    const name = label + ' / ' + service;
    if (current.some(m => m.name === name)) continue;
    await call('add', {
      name, type: path ? 'http' : 'port', hostname: '127.0.0.1', port,
      url: 'http://127.0.0.1:' + port + (path || '/'), method: 'GET',
      interval: 120, retryInterval: 30, maxretries: 2, timeout: 15,
      notificationIDList: {}, accepted_statuscodes: ['200-299'], conditions: [],
    });
  }
  await call('getMonitorList');
  for (const [service, [port, path]] of Object.entries(checks)) {
    const matches = current.filter(m => m.name === label + ' / ' + service);
    if (matches.length !== 1) throw new Error('Monitor count mismatch for ' + service);
    const [monitor] = matches;
    const valid = path
      ? monitor.type === 'http' && monitor.url === 'http://127.0.0.1:' + port + path
      : monitor.type === 'port' && monitor.hostname === '127.0.0.1' && Number(monitor.port) === port;
    if (!valid) throw new Error('Monitor target mismatch for ' + service);
  }
  console.log('Verified monitors', Object.keys(checks).length);
}
sync().catch(err => {
  console.error('Uptime Kuma', err.message);
  process.exitCode = 1;
}).finally(() => socket.close());
