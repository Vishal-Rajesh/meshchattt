// Run with Node 24 after starting the phone relay and forwarding tcp:13000 to
// tcp:3000 using adb. Uses ephemeral keys and no external dependencies.
const crypto = require('node:crypto');
const canonical = x => Array.isArray(x) ? `[${x.map(canonical).join(',')}]` : x && typeof x === 'object' ? `{${Object.keys(x).sort().map(k => `${JSON.stringify(k)}:${canonical(x[k])}`).join(',')}}` : JSON.stringify(x);
const signing = crypto.generateKeyPairSync('ed25519');
const exchange = crypto.generateKeyPairSync('x25519');
const pub = signing.publicKey.export({ type: 'spki', format: 'der' }).subarray(-32);
const xpub = exchange.publicKey.export({ type: 'spki', format: 'der' }).subarray(-32);
const id = crypto.createHash('sha256').update(pub).digest('hex');
function packet(type, to, data) {
  const now = Date.now();
  const p = { v: 1, id: crypto.randomBytes(24).toString('base64url'), type, from: id, name: 'Desktop probe', key: pub.toString('base64'), xkey: xpub.toString('base64'), to, created: now, expires: now + 60000, budget: 3, data };
  p.sig = crypto.sign(null, Buffer.from(canonical(p)), signing.privateKey).toString('base64');
  p.hops = 3;
  return p;
}
const socket = new WebSocket('ws://127.0.0.1:13000/ws');
let sent = false;
const deadline = setTimeout(() => { console.error('Phone relay did not respond'); process.exit(1); }, 10000);
socket.addEventListener('open', () => socket.send(JSON.stringify(packet('hello', '*', { relay: false }))));
socket.addEventListener('error', () => { console.error('Start the phone relay and adb port forwarding first'); process.exit(1); });
socket.addEventListener('message', event => {
  const p = JSON.parse(event.data);
  if (p.type !== 'hello' || sent) return;
  const key = Buffer.from(p.key, 'base64');
  const immutable = { ...p }; delete immutable.sig; delete immutable.hops;
  const der = Buffer.concat([Buffer.from('302a300506032b6570032100', 'hex'), key]);
  if (crypto.createHash('sha256').update(key).digest('hex') !== p.from || !crypto.verify(null, Buffer.from(canonical(immutable)), crypto.createPublicKey({ key: der, format: 'der', type: 'spki' }), Buffer.from(p.sig, 'base64'))) {
    console.error('Phone identity signature rejected'); process.exit(1);
  }
  clearTimeout(deadline);
  sent = true;
  console.log('Android relay identity signature verified');
  socket.send(JSON.stringify(packet('text', '#LongFast', { body: 'Android relay smoke test passed.' })));
  console.log('Signed channel message sent to Android');
  setTimeout(() => { socket.close(); process.exit(0); }, 500);
});
