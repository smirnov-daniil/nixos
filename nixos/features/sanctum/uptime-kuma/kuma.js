const { io } = require(process.argv[2]);
const fs = require('node:fs');
const { username, password, token, setup } = JSON.parse(fs.readFileSync(0, 'utf8'));
const { port, checks, defaults } = JSON.parse(fs.readFileSync(process.env.KUMA_MONITORS, 'utf8'));
const base = 'http://127.0.0.1:' + port;
const socket = io(base, { extraHeaders: { Origin: base }, reconnection: false });
let current;
socket.on('monitorList', list => { current = Object.values(list); });
const call = async (name, ...args) => {
  const result = await socket.timeout(15000).emitWithAck(name, ...args);
  if (!result?.ok) throw new Error(name + ' failed');
  return result;
};
function identify([key, target]) {
  const marker = 'sanctum/' + key;
  const paused = marker + '/disabled';
  const matches = current.filter(m => m.description === marker || m.description === paused || (target && m.name === target.name));
  if (matches.length > 1) throw new Error('Ambiguous monitor for ' + key);
  const [monitor] = matches;
  if (monitor && monitor.description !== marker && monitor.description !== paused) {
    const legacy = !monitor.description && monitor.type === target.type && monitor.interval === defaults.interval &&
      monitor.maxretries === defaults.maxretries && monitor.retryInterval === defaults.retryInterval &&
      (target.type === 'port' ? monitor.hostname === target.hostname :
        monitor.url === 'http://127.0.0.1:' + monitor.port + new URL(target.url).pathname);
    if (!legacy) throw new Error('Unmanaged monitor for ' + key);
  }
  return { target, monitor, marker, paused };
}
const same = (monitor, target) => Object.entries(target).every(([key, value]) => monitor[key] === value);
async function update({ target, monitor, marker, paused }) {
  if (!monitor) {
    if (target) await call('add', { ...defaults, ...target, description: marker });
    return;
  }
  if (!target && !monitor.active) return;
  if (target && monitor.description === marker && same(monitor, target)) return;
  const { monitor: details } = await call('getMonitor', monitor.id);
  if (details.name !== monitor.name || details.description !== monitor.description) throw new Error('Monitor changed during sync');
  const resume = target && monitor.description === paused && !monitor.active;
  await call('editMonitor', { ...details, ...target, description: target && !resume ? marker : paused });
  if (!target) await call('pauseMonitor', monitor.id);
  if (resume) {
    await call('resumeMonitor', monitor.id);
    await call('editMonitor', { ...details, ...target, description: marker });
  }
}
async function sync() {
  if (setup) await call('setup', username, password);
  await call('login', { username, password, token });
  await call('getMonitorList');
  if (!current) throw new Error('No monitor list');
  const plan = Object.entries(checks).map(identify);
  for (const item of plan) await update(item);
  await call('getMonitorList');
  for (const { monitor, target, marker } of Object.entries(checks).map(identify)) {
    if (target ? !monitor || monitor.description !== marker || !same(monitor, target) : monitor?.active) {
      throw new Error('Monitor mismatch for ' + marker);
    }
  }
  console.log('Verified monitors', Object.values(checks).filter(Boolean).length);
}
sync().catch(err => {
  console.error('Uptime Kuma', err.message);
  process.exitCode = 1;
}).finally(() => socket.close());
