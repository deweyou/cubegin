import type { Router } from 'vue-router'

export const scrambleStorageKey = 'cubegin.scramble-workbench.v1'
export const renderStorageKey = 'cubegin.render-workbench.v1'

export function readWorkbenchStorage(key: string): Record<string, string> {
  try {
    const value: unknown = JSON.parse(localStorage.getItem(key) ?? '{}')
    if (value && typeof value === 'object' && !Array.isArray(value)) {
      return Object.fromEntries(Object.entries(value).filter(([, item]) => typeof item === 'string'))
    }
  } catch {
    // The workbench can run without saved settings.
  }
  return {}
}

export function writeWorkbenchStorage(key: string, values: Record<string, string>) {
  try {
    localStorage.setItem(key, JSON.stringify(values))
  } catch {
    // Browser storage may be disabled or full.
  }
}

export function takeWorkbenchLink(router: Router, keys: readonly string[]) {
  const { path, query, hash } = router.currentRoute.value
  const remaining = { ...query }
  const settings = new URLSearchParams()
  for (const key of keys) {
    if (!Object.hasOwn(remaining, key)) continue
    const value = remaining[key]
    for (const item of Array.isArray(value) ? value : [value]) settings.append(key, item ?? '')
    delete remaining[key]
  }
  if (!settings.size) return undefined
  void router.replace({ path, query: remaining, hash })
  return settings
}
