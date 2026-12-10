import tailwindcss from '@tailwindcss/vite'
import { initialThemeScript } from './app/lib/theme'
import { localizedPaths } from './shared/utils/site-seo'

export default defineNuxtConfig({
  compatibilityDate: '2026-11-20',
  telemetry: false,
  runtimeConfig: {
    public: {
      appStoreId: '6838818301',
      feedbackEndpoint: '',
      siteUrl: '',
    },
  },
  css: ['~/assets/css/main.css'],
  app: {
    head: {
      script: [{ key: 'cubegin-theme', innerHTML: initialThemeScript }],
      link: [
        { rel: 'icon', type: 'image/png', sizes: '48x48', href: '/favicon.png' },
        { rel: 'icon', type: 'image/svg+xml', sizes: 'any', href: '/favicon.svg' },
        { rel: 'apple-touch-icon', sizes: '180x180', href: '/apple-touch-icon.png' },
      ],
    },
  },
  routeRules: {
    '/playground': { redirect: { to: localizedPaths.playground['zh-Hans'], statusCode: 308 } },
    '/en/playground': { redirect: { to: localizedPaths.playground.en, statusCode: 308 } },
    '/render-playground': { redirect: { to: localizedPaths.renderPlayground['zh-Hans'], statusCode: 308 } },
    '/en/render-playground': { redirect: { to: localizedPaths.renderPlayground.en, statusCode: 308 } },
  },
  modules: ['shadcn-nuxt'],
  shadcn: {
    componentDir: './app/components/ui',
  },
  vite: {
    plugins: [tailwindcss()],
    optimizeDeps: { exclude: ['cubegin'] },
  },
  nitro: {
    prerender: { failOnError: true },
  },
  hooks: {
    'nitro:config'(config) {
      if (!config.static) return

      config.prerender ??= {}
      config.prerender.routes ??= []
      config.prerender.routes.push(
        '/', '/en', '/algorithms', '/en/algorithms', '/privacy', '/en/privacy',
        '/feedback', '/en/feedback', '/robots.txt',
        ...Object.values(localizedPaths.playground),
        ...Object.values(localizedPaths.renderPlayground),
      )
    },
  },
})
