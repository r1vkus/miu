// Generate a standalone, offline sheet after --render --study --nobubble.
const fs = require('node:fs');
const path = require('node:path');
const base = path.join(__dirname, '..', 'preview');
const folder = path.join(base, 'frames', 'study');
const names = 'idle greet think code read testwait happy commit done error stress panic waiting bored sleep wake blush pout surprise giggle huh pet drag hum stretch yawn cocoa sneeze lookL night idle_sit code_sit waiting_sit peek_sit kick_sit hold_sit'.split(' ');
const labels = 'Spokój|Powitanie|Myślenie|Pisanie kodu|Czytanie|Trwają testy|Sukces|Commit|Gotowe|Błąd|Stres|Panika|Czeka na zgodę|Nuda|Sen|Pobudka|Rumieniec|Dąsy|Zaskoczenie|Śmiech|Zaciekawienie|Głaskanie|Przeciąganie|Nucenie|Przeciąganie się|Ziewanie|Kakao|Kichnięcie|Spojrzenie w bok|Późna pora|Na krawędzi okna|Pisanie na siedząco|Machanie|Zaglądanie|Bujanie nogami|Łapanie równowagi'.split('|');
const tiles = names.map((name, i) => {
  const img = fs.readFileSync(path.join(folder, 'emo_' + name + '.png'));
  if (img.length < 5000) throw new Error(name);
  return '<figure><img alt="" src="data:image/png;base64,' + img.toString('base64') + '"><figcaption>' + labels[i] + '</figcaption></figure>';
});
const html = `<!doctype html><html lang="pl"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Miu • Emocje i gesty</title><style>
body{margin:0 auto;padding:24px;max-width:1450px;background:#121724;color:#ecf4ff;font:15px "Segoe UI",sans-serif}h1{font-size:24px;margin:6px 0 24px}main{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,190px),1fr));gap:12px}figure{margin:0;background:linear-gradient(155deg,#2c384f,#1c2537);border:1px solid #35445c;border-radius:16px;overflow:hidden;text-align:center}img{display:block;width:100%;margin-top:-6%}figcaption{padding:0 6px 14px;font-weight:600}</style><h1>Miu　·　Emocje i gesty</h1><main>${tiles.join('')}</main></html>`;
fs.writeFileSync(path.join(base,'3d','miu.html'),html);
console.log(tiles.length, 'poses');
