import {
  Client,
  cacheExchange,
  type Exchange,
  fetchExchange,
  makeOperation,
  mapExchange,
} from '@urql/core'

export interface XixoOptions {
  url: string
  csrfToken?: () => string | null
  onUnauthorized?: () => void
  subscriptions?: Exchange
}

export type XixoClient = Client

export function createXixo(options: XixoOptions): XixoClient {
  const { url, csrfToken, onUnauthorized, subscriptions } = options

  const sent = () => ({
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-CSRF-Token': csrfToken?.() ?? '',
    },
  })

  return new Client({
    url,
    exchanges: [
      cacheExchange,
      mapExchange({
        onOperation(operation) {
          if (!operation.context.outlivesPage) return

          return makeOperation(operation.kind, operation, {
            ...operation.context,
            fetchOptions: { ...sent(), keepalive: true },
          })
        },
        onError(error) {
          if (error.response?.status === 401) onUnauthorized?.()
        },
      }),
      fetchExchange,
      ...(subscriptions ? [subscriptions] : []),
    ],
    fetchOptions: sent,
  })
}

export function metaCSRFToken(): string | null {
  const meta = document.querySelector('meta[name="csrf-token"]')
  return meta?.getAttribute('content') ?? null
}
