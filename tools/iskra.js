// Talk to the running Iskra app over UDP 127.0.0.1:47391 (local only). Used by you or by Claude.
//   node tools/iskra.js set <scale|quiet|sound|hidden|apps|okna|rzut|przypomnienia> <value>
//   node tools/iskra.js say "tekst"      - she says it (max 80 chars)
//   node tools/iskra.js emo <name>       - force emotion ("" = back to normal)
//   node tools/iskra.js emote [name]     - play an emote (kira nyan tehe jojo ninja fala serce, none = random)
//   node tools/iskra.js perch | home     - sit on the active window / jump back
//   node tools/iskra.js reload           - reload data/osobowosc.json (also automatic on save)
//   node tools/iskra.js status           - print data/status3d.json
const dgram = require('dgram'), fs = require('fs'), path = require('path');
const [cmd, a, b] = process.argv.slice(2);
const val = v => v === 'true' || v === 'on' ? true : v === 'false' || v === 'off' ? false : isNaN(+v) ? v : +v;
let msg;
switch (cmd) {
  case 'set': msg = { e: '_set', k: a, v: val(b) }; break;
  case 'say': msg = { e: '_say', v: a || '' }; break;
  case 'emo': msg = { e: '_emo', v: a || '' }; break;
  case 'ask': msg = { e: '_set', k: 'ask', v: a || '' }; break;   // type into her chat (test), answer in data/rozmowa.json
  case 'emote': msg = { e: '_set', k: 'emote', v: a || '' }; break;   // kira nyan tehe jojo ninja fala serce ("" = random)
  case 'pos': msg = { e: '_set', k: 'pos', v: [+a, +b] }; break;
  case 'cursor': msg = { e: '_set', k: 'cursor', v: a === 'off' || a === undefined ? 0 : [+a, +b] }; break;   // test: fake cursor position (real one never moves)
  case 'throw': msg = { e: '_set', k: 'throw', v: [+a, +b] }; break;
  case 'quit': msg = { e: '_quit' }; break;
  case 'summary': msg = { e: '_set', k: 'summary', v: 1 }; break;
  case 'perch': case 'home': case 'reload': case 'dress': case 'forget': msg = { e: '_set', k: cmd, v: 1 }; break;   // dress = she changes clothes, forget = clear her chat
  case 'status': console.log(fs.readFileSync(path.join(__dirname, '..', 'data', 'status3d.json'), 'utf8')); process.exit(0);
  default: console.log(fs.readFileSync(__filename, 'utf8').split('\n').slice(0, 8).join('\n')); process.exit(1);
}
const s = dgram.createSocket('udp4'), buf = Buffer.from(JSON.stringify(msg));
s.send(buf, 47391, '127.0.0.1', () => s.close());
