import { atom, read, update } from 'claude-code'
import type { Register } from 'claude-code'
import type { MiuView } from '../types'

// Miu in a pane beside the chat: one pre-rendered picture per mood, swapped on Claude's own events.
// No separate program, no network; reads only the tool name, the project folder name and whether a call failed.
const PANE = 'miu'
const view = atom({ plugin: 'miu-pane', key: 'view' } as const, { emo: 'greet', line: 'Hej! Jestem.', at: 0, errors: 0 } as MiuView, { shape: 'view-1' })

const LINES: Record<string, string[]> = {
  greet: ['Hej! Jestem.', 'Cześć, zaczynamy?', 'O, jesteś!'],
  think: ['Myślę…', 'Hmm, ogarniam to.', 'Daj mi chwilkę.'],
  code: ['Piszę kod…', 'Stukam w klawiaturę.', 'Zmieniam pliki.'],
  read: ['Czytam pliki…', 'Szukam…', 'Przeglądam projekt.'],
  testwait: ['Odpalam komendę…', 'Czekam na wynik…', 'Leci…'],
  happy: ['Przeszło!', 'Zielono!', 'Działa!'],
  error: ['Hmm… błąd.', 'Coś nie wyszło.', 'Ups.'],
  stress: ['Trzeci błąd z rzędu…', 'No weź…', 'Spokojnie, ogarniemy.'],
  waiting: ['Hej, potrzebuję cię!', 'Czekam na twoją zgodę.', 'Zerknij tu, proszę.'],
  done: ['Gotowe ✓', 'Zrobione ✓', 'Skończone ✓'],
  idle: ['…', 'Jestem tu.', 'Spokojnie.'],
  bored: ['Nudzę się trochę.', 'Coś robimy?', 'Cisza…'],
  sleep: ['zzz…', 'zzz…', 'zzz…'],
}
const CODE = new Set(['Edit', 'Write', 'MultiEdit', 'NotebookEdit'])
const READ = new Set(['Read', 'Grep', 'Glob', 'WebFetch', 'WebSearch', 'LS'])
const SHELL = new Set(['Bash', 'PowerShell'])
const pics: Record<string, string> = {}
let last = ''

function pick(emo: string): string {
  const list = LINES[emo] ?? LINES.idle
  let s = list[Math.floor(Math.random() * list.length)]
  if (s === last && list.length > 1) s = list[(list.indexOf(s) + 1) % list.length]
  last = s
  return s
}

// never lets a drawing problem reach Claude: every write of hers is best effort
async function set($: any, emo: string, line?: string) {
  try {
    const now = await $.clock.now()
    await update($, view, v => ({ ...v, emo, line: line ?? pick(emo), at: now }))
  } catch {}
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    for (const k of Object.keys(LINES)) {
      try { pics[k] = (await $.fs.read(`${$.plugin.root}/assets/claude/${k}.png`, { as: 'bytes' })).base64 } catch {}
    }
    await $.command.register({ name: 'miu', description: 'Pokaż Miu w panelu obok czatu' })
    void $.ui.open({ id: PANE, title: 'Miu' })
    await set($, 'greet')
    // quiet time: bored after 3 min, asleep after 10; the next event wakes her
    $.clock.every(30000, async () => {
      const v = await read($, view); const now = await $.clock.now()
      if (['think', 'code', 'read', 'testwait', 'waiting'].includes(v.emo)) return
      if (now - v.at > 600000 && v.emo !== 'sleep') await update($, view, x => ({ ...x, emo: 'sleep', line: pick('sleep') }))
      else if (now - v.at > 180000 && !['bored', 'sleep'].includes(v.emo)) await update($, view, x => ({ ...x, emo: 'bored', line: pick('bored') }))
      else if (now - v.at > 25000 && ['greet', 'happy', 'done', 'error'].includes(v.emo)) await update($, view, x => ({ ...x, emo: 'idle', line: pick('idle') }))
    })
    return next(e)
  })

  on('command.run', { command: 'miu' }, async $ => {
    const r = await $.ui.open({ id: PANE, title: 'Miu' })
    return { text: r.isPlaced ? 'Miu jest w panelu.' : 'Ta apka nie pokazuje paneli wtyczek (np. T3 Code). Użyj wersji okienkowej Miu.' }
  })

  on('prompt.submit', async ($, e, next) => { await set($, 'think').catch(() => {}); return next(e) })

  on('tool.check', async ($, e, next) => {
    const r = await next(e)
    if (r.decision === 'ask') await set($, 'waiting', `Czekam na zgodę: ${e.tool}`).catch(() => {})
    return r
  })

  on('tool.call', async ($, e, next) => {
    const t = String(e.tool)
    await set($, CODE.has(t) ? 'code' : READ.has(t) ? 'read' : SHELL.has(t) ? 'testwait' : 'think')
    const r: any = await next(e)
    try {
    if (r && r.isError) {
      const v = await read($, view)
      const n = v.errors + 1
      await update($, view, x => ({ ...x, errors: n }))
      await set($, n >= 3 ? 'stress' : 'error')
    } else {
      await update($, view, x => ({ ...x, errors: 0 }))
      if (SHELL.has(t)) await set($, 'happy')
    }
    } catch {}
    return r
  })

  on('turn.complete', async ($, e, next) => {
    const r = await next(e)
    try {
    const root = String(await $.session.root()).replace(/[\\/]+$/, '')
    const proj = root.split(/[\\/]/).pop() || ''
    if ((e as any).reason === 'answer') await set($, 'done', `Gotowe ✓ ${proj}`)
    else if ((e as any).reason === 'error') await set($, 'error', 'Coś się wysypało po drodze.')
    else await set($, 'idle')
    } catch {}
    return r
  })

  on('ui.render', { component: 'Pane', requestId: PANE }, async ($, e) => {
    const { Box, Text, Image } = $.ui.resolve(e)
    const v = await read($, view)
    const pic = pics[v.emo] ?? pics.idle
    const cols = Math.max(12, Math.min(34, (e.viewport?.columns ?? 34) - 2))
    const rows = Math.round(cols * 0.55)
    return (
      <Box flexDirection="column" gap={1} alignItems="center">
        {pic ? <Image source={{ png: pic }} columns={cols} rows={rows} alt={`Miu: ${v.emo}`} /> : <Text dimColor>(brak obrazka)</Text>}
        <Text bold>{v.line}</Text>
      </Box>
    )
  })
}
