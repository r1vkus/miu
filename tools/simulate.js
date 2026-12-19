// Sends a scripted sequence of fake hook events to Iskra over UDP (same format as hook/iskra-hook.exe).
// Usage: node tools/simulate.js [speed=1] [spam]
const dgram = require('dgram'); const sock = dgram.createSocket('udp4');
const speed = parseFloat(process.argv[2] || '1'); const spam = process.argv[3] === 'spam';
const P = 'symulacja';
const send = (e, t = '', k = '', n = '', s = 'sim1') => new Promise(r => sock.send(JSON.stringify({ e, t, p: P, s, k, n, sim: 1 }), 47391, '127.0.0.1', () => r()));
const wait = ms => new Promise(r => setTimeout(r, ms / speed));
const steps = [
  ['SessionStart'], ['UserPromptSubmit'], ['PreToolUse', 'Read'], ['PostToolUse', 'Read'], ['PreToolUse', 'Grep'],
  ['PreToolUse', 'Edit'], ['PostToolUse', 'Edit'], ['PreToolUse', 'Bash', 'test'], ['PostToolUse', 'Bash', 'test'],
  ['PreToolUse', 'Bash'], ['PostToolUseFailure', 'Bash'], ['PostToolUseFailure', 'Bash'], ['PostToolUseFailure', 'Bash'],
  ['PermissionRequest', 'Bash'], ['Notification', '', '', 'permission_prompt'], ['PreToolUse', 'Bash', 'commit'], ['PostToolUse', 'Bash', 'commit'],
  ['SubagentStart'], ['SubagentStop'], ['PreCompact'], ['Stop'], ['SessionEnd'],
];
(async () => {
  if (spam) {
    const t0 = Date.now(); let n = 0;
    while (Date.now() - t0 < 30000) { const s = steps[n % steps.length]; await send(...s); n++; await new Promise(r => setTimeout(r, 10)); }
    console.log('spam sent', n, 'events in 30 s');
  } else {
    for (const s of steps) { console.log(new Date().toISOString().slice(11, 19), s.join(' ')); await send(...s); await wait(s[0] === 'PermissionRequest' ? 6000 : 3500); }
  }
  sock.close();
})();
