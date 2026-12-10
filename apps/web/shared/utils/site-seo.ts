export const localizedPaths = {
  home: { 'zh-Hans': '/', en: '/en/' },
  algorithms: { 'zh-Hans': '/algorithms/', en: '/en/algorithms/' },
  privacy: { 'zh-Hans': '/privacy/', en: '/en/privacy/' },
  playground: { 'zh-Hans': '/playground/scramble/', en: '/en/playground/scramble/' },
  renderPlayground: { 'zh-Hans': '/playground/render/', en: '/en/playground/render/' },
  feedback: { 'zh-Hans': '/feedback/', en: '/en/feedback/' },
} as const

export const playgroundNames = {
  playground: { 'zh-Hans': '打乱生成', en: 'Scramble Generator' },
  renderPlayground: { 'zh-Hans': '魔方渲染', en: 'Puzzle Renderer' },
} as const

export type SitePage = keyof typeof localizedPaths
export type SiteLanguage = keyof typeof localizedPaths.home

export const indexablePages = ['home', 'algorithms', 'privacy', 'playground'] as const

export function siteOrigin(value: string) {
  try {
    const url = new URL(value)
    if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password
      || url.pathname !== '/' || url.search || url.hash) return undefined
    return url.origin
  } catch {
    return undefined
  }
}
