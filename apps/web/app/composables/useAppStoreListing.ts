export function useAppStoreListing(): { id: string, url: string } | undefined {
  const { appStoreId } = useRuntimeConfig().public
  if (!/^\d+$/.test(appStoreId)) return undefined

  return { id: appStoreId, url: `https://apps.apple.com/app/id${appStoreId}` }
}
