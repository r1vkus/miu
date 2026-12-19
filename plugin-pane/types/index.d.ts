export type MiuView = { emo: string; line: string; at: number; errors: number }
declare module 'claude-code' {
  interface PluginState {
    'miu-pane': { view: MiuView }
  }
}
