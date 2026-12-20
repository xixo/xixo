import { matchPath } from 'react-router-dom'

export interface Frame {
  file: string
  line: number
  column: number
  function?: string
}

interface Held {
  errorClass: string
  message: string
  stack: Frame[]
  screen: string
  times: number
  firstAt: string
  lastAt: string
}

type Send = (
  reports: (Held & { source: 'web'; platform: string })[],
) => Promise<number>

const MOST = 20
const MOST_FRAMES = 20
const MOST_TEXT = 600
const PAUSE = 2000

const SCREENS = [
  '/',
  '/items/:id',
  '/todos',
  '/music',
  '/music/:key',
  '/podcasts',
  '/podcasts/:id',
  '/settings/account',
  '/settings/preferences',
  '/settings/resources',
  '/settings/resources/:id',
  '/settings/activity',
  '/settings/health',
  '/link/:code',
  '/:slug',
]

const AWAY =
  /failed to fetch|load failed|networkerror|network connection was lost|the internet connection appears/i
const HARMLESS = /ResizeObserver loop|^Script error\.?$/
const EXTENSION = /(?:chrome|moz|safari-web|safari|ms-browser)-extension:\/\//
const ADDRESS = /\b[a-z][a-z0-9+.-]*:\/\/[^\s"'<>]+/gi

const V8 = /^\s*at (?:(?:async )?(.*?) \()?(\S+?):(\d+):(\d+)\)?$/
const OTHERS = /^(.*?)@(\S+?):(\d+):(\d+)$/

export function framesOf(stack = ''): Frame[] {
  return stack
    .split('\n')
    .flatMap((line) => {
      const found = V8.exec(line) ?? OTHERS.exec(line)
      if (!found) return []

      const [, named, file, at, column] = found

      return [
        {
          file,
          line: Number(at),
          column: Number(column),
          ...(named ? { function: named } : {}),
        },
      ]
    })
    .slice(0, MOST_FRAMES)
}

export function screenOf(path: string) {
  return SCREENS.find((pattern) => matchPath(pattern, path)) ?? '/*'
}

const BROWSERS: [string, RegExp][] = [
  ['Edge', /Edg(?:iOS|A)?\/(\d+)/],
  ['Firefox', /(?:Firefox|FxiOS)\/(\d+)/],
  ['Chrome', /(?:Chrome|CriOS)\/(\d+)/],
  ['Safari', /Version\/(\d+).*Safari/],
]

const SYSTEMS: [string, RegExp][] = [
  ['iOS', /(?:iPhone|iPad).*? OS (\d+)/],
  ['Android', /Android (\d+)/],
  ['macOS', /Macintosh/],
  ['Windows', /Windows/],
  ['Linux', /Linux/],
]

function named(among: [string, RegExp][], agent: string) {
  for (const [name, pattern] of among) {
    const found = pattern.exec(agent)
    if (found) return found[1] ? `${name} ${found[1]}` : name
  }

  return null
}

export function platformOf(agent: string) {
  return [named(BROWSERS, agent), named(SYSTEMS, agent)]
    .filter(Boolean)
    .join(', ')
}

function worthTelling(error: Error) {
  if (error.name === 'AbortError') return false
  if (AWAY.test(error.message) || HARMLESS.test(error.message)) return false

  return !EXTENSION.test(error.stack ?? '')
}

function told(message: string) {
  const sought = new URLSearchParams(window.location.search).get('q')?.trim()
  const said = message.replace(ADDRESS, '[address]')

  return (sought ? said.replaceAll(sought, '[left out]') : said).slice(
    0,
    MOST_TEXT,
  )
}

export function createReporter(send: Send) {
  const waiting = new Map<string, Held>()
  const seen = new Set<string>()
  let pause: number | undefined

  const flush = async () => {
    window.clearTimeout(pause)
    pause = undefined
    if (waiting.size === 0) return false

    const platform = platformOf(navigator.userAgent)
    const reports = [...waiting.values()].map((held) => ({
      ...held,
      source: 'web' as const,
      platform,
    }))
    waiting.clear()

    try {
      return (await send(reports)) > 0
    } catch {
      return false
    }
  }

  const hold = (thrown: unknown) => {
    const error = thrown instanceof Error ? thrown : new Error(String(thrown))
    if (!worthTelling(error)) return false

    const stack = framesOf(error.stack)
    const message = told(error.message)
    const key = [error.name, stack[0]?.file, stack[0]?.line, stack[0]?.column]
      .concat(stack.length ? [] : [message])
      .join('|')
    const now = new Date().toISOString()
    const held = waiting.get(key)

    if (held) {
      held.times += 1
      held.lastAt = now
      return true
    }

    if (!seen.has(key) && seen.size >= MOST) return false

    seen.add(key)
    waiting.set(key, {
      errorClass: error.name,
      message,
      stack,
      screen: screenOf(window.location.pathname),
      times: 1,
      firstAt: now,
      lastAt: now,
    })

    return true
  }

  return {
    flush,
    caught(thrown: unknown) {
      if (hold(thrown)) pause ??= window.setTimeout(flush, PAUSE)
    },
    tell(thrown: unknown) {
      return hold(thrown) ? flush() : Promise.resolve(false)
    },
  }
}

export type Reporter = ReturnType<typeof createReporter>

export function watch(reporter: Reporter) {
  const fell = (event: ErrorEvent) => {
    if (event.error) reporter.caught(event.error)
  }
  const refused = (event: PromiseRejectionEvent) =>
    reporter.caught(event.reason)
  const leaving = () => {
    if (document.visibilityState === 'hidden') reporter.flush()
  }

  window.addEventListener('error', fell)
  window.addEventListener('unhandledrejection', refused)
  document.addEventListener('visibilitychange', leaving)

  return () => {
    window.removeEventListener('error', fell)
    window.removeEventListener('unhandledrejection', refused)
    document.removeEventListener('visibilitychange', leaving)
  }
}
