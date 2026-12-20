import {
  Client,
  type CombinedError,
  cacheExchange,
  type Exchange,
  fetchExchange,
  makeOperation,
  mapExchange,
  type Operation,
} from '@urql/core'
import { Kind } from 'graphql'

export interface XixoOptions {
  url: string
  csrfToken?: () => string | null
  onUnauthorized?: () => void
  onUnusable?: (error: Error, operation: string) => void
  subscriptions?: Exchange
}

export type XixoClient = Client

function unusable(error: CombinedError) {
  if (error.networkError) return error.response?.ok === true

  return error.graphQLErrors.some((held) => held.extensions?.code)
}

function nameOf(operation: Operation) {
  const named = operation.query.definitions.find(
    (held) => held.kind === Kind.OPERATION_DEFINITION,
  )

  return (named && 'name' in named && named.name?.value) || 'unnamed'
}

export function createXixo(options: XixoOptions): XixoClient {
  const { url, csrfToken, onUnauthorized, onUnusable, subscriptions } = options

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
        onError(error, operation) {
          if (operation.context.quiet) return
          if (error.response?.status === 401) onUnauthorized?.()
          else if (unusable(error)) onUnusable?.(error, nameOf(operation))
        },
      }),
      fetchExchange,
      ...(subscriptions ? [subscriptions] : []),
    ],
    fetchOptions: sent,
    preferGetMethod: false,
  })
}

export function metaCSRFToken(): string | null {
  const meta = document.querySelector('meta[name="csrf-token"]')
  return meta?.getAttribute('content') ?? null
}
