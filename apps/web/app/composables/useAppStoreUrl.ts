export function useAppStoreUrl(): string | undefined {
  const { appStoreId } = useRuntimeConfig().public
  return /^\d+$/.test(appStoreId) ? `https://apps.apple.com/app/id${appStoreId}` : undefined
}
