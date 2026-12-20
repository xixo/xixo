import '@mantine/core/styles.css'
import '../styles/xixo.css'

import { MantineProvider } from '@mantine/core'
import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { BrowserRouter } from 'react-router-dom'
import { XixoProvider } from 'xixo/react'
import { App } from '../components/App'
import { Fallen } from '../components/Fallen'
import { watch } from '../report'
import { theme } from '../theme'
import { client, reporter } from '../xixo'

const root = document.getElementById('root')

watch(reporter)

if (root) {
  createRoot(root).render(
    <StrictMode>
      <MantineProvider theme={theme} defaultColorScheme="auto">
        <XixoProvider client={client}>
          <BrowserRouter>
            <Fallen what="xixo could not start">
              <App />
            </Fallen>
          </BrowserRouter>
        </XixoProvider>
      </MantineProvider>
    </StrictMode>,
  )
}

if (import.meta.env.PROD && 'serviceWorker' in navigator) {
  navigator.serviceWorker.register('/sw.js').catch((error) => {
    console.warn('xixo could not install its offline page', error)
  })
}
