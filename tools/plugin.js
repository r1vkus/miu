// Install / update / remove the "miu" Claude Code plugin in every config dir (~/.claude, ~/.claude-b, ...).
//   node tools/plugin.js install | uninstall | status
// install also takes the older hooks out of settings.json (tools/hooks.js uninstall: backs the files up, leaves foreign hooks alone),
// otherwise every event would arrive twice.
const { execFileSync } = require('child_process');
const fs = require('fs'), path = require('path'), os = require('os');
const ROOT = path.resolve(__dirname, '..'), home = os.homedir(), mode = process.argv[2] || 'status';
const dirs = fs.readdirSync(home).filter(d => /^\.claude(-[a-z0-9]+)?$/i.test(d)).map(d => path.join(home, d))
  .filter(d => fs.existsSync(path.join(d, 'settings.json')));
function claude(dir, ...args) {
  const env = { ...process.env }; delete env.CLAUDE_CONFIG_DIR; delete env.CLAUDECODE;
  if (path.basename(dir) !== '.claude') env.CLAUDE_CONFIG_DIR = dir;          // the default one keeps its .claude.json in the home dir
  try { return execFileSync(path.join(home, '.local', 'bin', 'claude.exe'), ['plugin', ...args], { env, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], timeout: 60000 }).trim(); }
  catch (e) { return 'ERR ' + String(e.stderr || e.stdout || e.message).trim(); }
}
const bak = path.join(ROOT, 'backups', 'plugin-' + new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19));
let ok = true;
for (const d of dirs) {
  const log = [];
  if (mode !== 'status') { fs.mkdirSync(bak, { recursive: true }); fs.copyFileSync(path.join(d, 'settings.json'), path.join(bak, path.basename(d) + '-settings.json')); }
  if (mode === 'install') {
    log.push(claude(d, 'marketplace', 'add', ROOT), claude(d, 'marketplace', 'update', 'miu'), claude(d, 'install', 'miu@miu'), claude(d, 'update', 'miu@miu'));
  } else if (mode === 'uninstall') log.push(claude(d, 'uninstall', 'miu@miu'), claude(d, 'marketplace', 'remove', 'miu'));
  const on = (JSON.parse(fs.readFileSync(path.join(d, 'settings.json'), 'utf8').replace(/^\uFEFF/, '')).enabledPlugins || {})['miu@miu'] === true;
  if (mode === 'install' && !on) ok = false;
  console.log(`${on ? 'ON ' : 'off'} ${d}${log.length && (mode === 'install') !== on ? '\n  ' + log.join('\n  ') : ''}`);
}
if (mode === 'install' && ok) console.log(execFileSync(process.execPath, [path.join(__dirname, 'hooks.js'), 'uninstall'], { encoding: 'utf8' }));
