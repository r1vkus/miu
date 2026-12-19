import { expect, test } from 'claude-code/testing'

const PANE = {
  plugin: 'miu-pane', component: 'Pane', requestId: 'miu',
  props: { title: 'Miu', isFocused: false, bodyColumns: 34, placement: 'dock', scroll: { offset: 0, bodyRows: 30 }, view: {} },
} as const

test('Miu follows the turn: work, error, waiting, done', async ($, on) => {
  on('command.register', () => ({ value: { command: 'miu' } }))
  on('ui.open', () => ({ value: { isPlaced: true } }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('session.root', () => ({ value: 'C:/projekty/moja-apka' }))
  let t = 1000
  on('clock.now', () => ({ value: (t += 1000) }))
  on('clock.every', () => ({ value: undefined }))
  on('fs.read', () => ({ value: { base64: 'iVBORw0KGgo=' } }))
  on('tool.call', (_, e: any) => (e.tool === 'Grep' ? { result: 'boom', isError: true } : { result: {} }))
  let ask = false
  on('tool.check', () => ({ decision: ask ? 'ask' : 'allow' }))
  on('turn.complete', (_, e: any) => ({ text: e.answer }))

  await $.session.start({ cwd: 'C:/projekty/moja-apka', surface: 'desktop', isInteractive: true })
  const look = async () => {
    const ui = await $.ui.mount({ ...PANE, surface: 'desktop' })
    const img = await ui.find({ type: 'Image' })
    const txt = await ui.find({ type: 'Text' })
    await ui.unmount()
    return { alt: (img as any)?.props?.alt ?? '', text: txt?.text ?? '' }
  }
  expect((await look()).alt).toBe('Miu: greet')

  await $.tool.call({ tool: 'Bash', command: 'npm test' })
  expect((await look()).alt).toBe('Miu: happy')

  await $.tool.call({ tool: 'Grep', pattern: 'x' } as any)
  expect((await look()).alt).toBe('Miu: error')
  await $.tool.call({ tool: 'Grep', pattern: 'x' } as any)
  await $.tool.call({ tool: 'Grep', pattern: 'x' } as any)
  expect((await look()).alt).toBe('Miu: stress')
  ask = true
  await ($.tool as any).check({ tool: 'Bash', input: { command: 'rm x' } })
  ask = false
  const w = await look()
  expect(w.alt).toBe('Miu: waiting')
  expect(w.text).toBe('Czekam na zgodę: Bash')

  await ($.turn as any).complete({ reason: 'answer', answer: 'ok', durationMs: 5000 })
  const d = await look()
  expect(d.alt).toBe('Miu: done')
  expect(d.text).toBe('Gotowe ✓ moja-apka')
})
