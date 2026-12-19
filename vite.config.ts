import { mkdir, readdir, rename, rm } from 'node:fs/promises'
import { join } from 'node:path'
import react from '@vitejs/plugin-react'
import { defineConfig, type Plugin } from 'vite'
import RubyPlugin from 'vite-plugin-ruby'

const clientPort = Number(process.env.DEV_CLIENT_PORT) || undefined
const allowedHosts = process.env.DEV_ALLOWED_HOSTS?.split(',').filter(Boolean)

const SOURCE_MAPS = join(import.meta.dirname, 'source-maps')

function keepSourceMaps(): Plugin {
  return {
    name: 'keep-source-maps',
    apply: 'build',
    async writeBundle({ dir }) {
      const assets = join(dir ?? '', 'assets')
      const maps = (await readdir(assets)).filter((name) =>
        name.endsWith('.map'),
      )

      await rm(SOURCE_MAPS, { recursive: true, force: true })
      await mkdir(SOURCE_MAPS)
      await Promise.all(
        maps.map((name) => rename(join(assets, name), join(SOURCE_MAPS, name))),
      )
    },
  }
}

export default defineConfig({
  build: { sourcemap: 'hidden' },
  plugins: [react(), RubyPlugin(), keepSourceMaps()],
  server: clientPort
    ? {
        allowedHosts,
        ws: { clientPort },
        watch: { usePolling: true, interval: 300 },
      }
    : undefined,
})
