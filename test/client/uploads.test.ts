import { afterEach, describe, expect, test, vi } from 'vitest'
import {
  type Dropped,
  type Failure,
  type Twin,
  upload,
} from '../../app/javascript/uploads'

function watching() {
  const failures: Failure[] = []
  const sent: string[] = []
  const twins: Twin[] = []

  return {
    failures,
    sent,
    twins,
    handlers: {
      onFound: () => {},
      onWalked: () => {},
      onSent: (path: string) => sent.push(path),
      onTwin: (twin: Twin) => twins.push(twin),
      onFailed: (failure: Failure) => failures.push(failure),
    },
  }
}

function batch(count: number): Dropped[] {
  return Array.from({ length: count }, (_, at) => ({
    path: `file-${at}.txt`,
    open: async () => new File(['x'], `file-${at}.txt`),
  }))
}

function answering(status: number, error?: string) {
  return vi.fn(async () => ({
    ok: status >= 200 && status < 300,
    status,
    json: async () => (error ? { error } : {}),
  }))
}

function atOnce(run: () => void) {
  run()

  return 0
}

afterEach(() => vi.unstubAllGlobals())

describe('upload', () => {
  test('sends everything and reports each path', async () => {
    vi.stubGlobal('fetch', answering(200))

    const seen = watching()

    await upload(
      { files: batch(3) },
      seen.handlers,
      null,
      new AbortController().signal,
    )

    expect(seen.sent.sort()).toEqual(['file-0.txt', 'file-1.txt', 'file-2.txt'])
    expect(seen.failures).toEqual([])
  })

  test('reports a file the server already holds as a twin, not as sent', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => ({
        ok: true,
        status: 200,
        json: async () => ({ duplicate: true, twin: 'drop/march.txt' }),
      })),
    )

    const seen = watching()

    await upload(
      { files: batch(1) },
      seen.handlers,
      null,
      new AbortController().signal,
    )

    expect(seen.sent).toEqual([])
    expect(seen.failures).toEqual([])
    expect(seen.twins).toEqual([{ path: 'file-0.txt', twin: 'drop/march.txt' }])
  })

  test('settles when a drop larger than the buffer is stopped part way', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => {
        await new Promise((resolve) => setTimeout(resolve, 5))

        return { ok: true, status: 200, json: async () => ({}) }
      }),
    )

    const control = new AbortController()
    const seen = watching()

    const running = upload(
      { files: batch(2000) },
      seen.handlers,
      null,
      control.signal,
    )

    setTimeout(() => control.abort(), 20)

    await expect(
      Promise.race([
        running.then(() => 'settled'),
        new Promise((resolve) => setTimeout(() => resolve('hung'), 2000)),
      ]),
    ).resolves.toBe('settled')
  })

  test('a refusal is reported once rather than asked three times', async () => {
    const fetching = answering(422, 'that kind is not accepted')

    vi.stubGlobal('fetch', fetching)

    const seen = watching()

    await upload(
      { files: batch(1) },
      seen.handlers,
      null,
      new AbortController().signal,
    )

    expect(fetching).toHaveBeenCalledTimes(1)
    expect(seen.failures).toEqual([
      { path: 'file-0.txt', reason: 'that kind is not accepted' },
    ])
  })

  test('a server that is merely struggling is asked again', async () => {
    const fetching = answering(503)

    vi.stubGlobal('fetch', fetching)

    const seen = watching()

    await upload(
      { files: batch(1) },
      seen.handlers,
      null,
      new AbortController().signal,
    )

    expect(fetching).toHaveBeenCalledTimes(3)
    expect(seen.failures).toHaveLength(1)
  })

  test('signing out mid-batch raises rather than failing every file in turn', async () => {
    vi.stubGlobal('fetch', answering(401))

    const seen = watching()

    await expect(
      upload(
        { files: batch(20) },
        seen.handlers,
        null,
        new AbortController().signal,
      ),
    ).rejects.toThrow(/sign in again/)

    expect(seen.failures).toEqual([])
  })

  test('sends a file straight to the storage when the server offers it', async () => {
    const fetching = vi.fn(async (url: string, _asked?: RequestInit) => {
      if (url === '/uploads/direct')
        return {
          ok: true,
          status: 201,
          json: async () => ({
            direct: true,
            id: 'ticket-1',
            method: 'PUT',
            url: 'https://bucket.example/files/file-0.txt?signed',
            headers: { 'content-type': 'text/plain' },
          }),
        }

      return {
        ok: true,
        status: url.startsWith('https:') ? 200 : 202,
        json: async () => ({}),
      }
    })

    vi.stubGlobal('fetch', fetching)

    const seen = watching()

    await upload(
      { files: batch(1) },
      seen.handlers,
      null,
      new AbortController().signal,
    )

    expect(fetching.mock.calls.map(([url]) => url)).toEqual([
      '/uploads/direct',
      'https://bucket.example/files/file-0.txt?signed',
      '/uploads/direct/ticket-1',
    ])
    expect(fetching.mock.calls[1][1]?.method).toBe('PUT')
    expect(seen.sent).toEqual(['file-0.txt'])
    expect(seen.failures).toEqual([])
  })

  function storageInParts(failing: (url: string) => boolean = () => false) {
    return vi.fn(async (url: string, asked?: RequestInit) => {
      if (url === '/uploads/direct')
        return {
          ok: true,
          status: 201,
          json: async () => ({
            direct: true,
            id: 'ticket-1',
            parts: { count: 3, size: 4 },
          }),
        }

      if (failing(url))
        return { ok: false, status: 500, json: async () => ({}) }

      const part = url.match(/\/parts\/(\d+)$/)

      if (part)
        return {
          ok: true,
          status: 200,
          json: async () => ({
            method: 'PUT',
            url: `https://bucket.example/film?partNumber=${part[1]}`,
            headers: {},
          }),
        }

      return {
        ok: true,
        status: asked?.method === 'DELETE' ? 204 : 202,
        json: async () => ({}),
      }
    })
  }

  const film: Dropped[] = [
    {
      path: 'film.bin',
      open: async () => new File(['0123456789'], 'film.bin'),
    },
  ]

  test('sends a large file to the storage in parts, then finishes', async () => {
    const fetching = storageInParts()

    vi.stubGlobal('fetch', fetching)

    const seen = watching()

    await upload(
      { files: film },
      seen.handlers,
      null,
      new AbortController().signal,
    )

    const sizes = Object.fromEntries(
      fetching.mock.calls
        .filter(([url]) => url.startsWith('https:'))
        .map(([url, asked]) => [
          url.split('=')[1],
          ((asked as RequestInit).body as Blob).size,
        ]),
    )

    expect(JSON.parse(fetching.mock.calls[0][1]?.body as string).parts).toBe(
      true,
    )
    expect(sizes).toEqual({ '1': 4, '2': 4, '3': 2 })
    expect(fetching.mock.calls.at(-1)?.[0]).toBe('/uploads/direct/ticket-1')
    expect(fetching.mock.calls.at(-1)?.[1]?.method).toBe('POST')
    expect(seen.sent).toEqual(['film.bin'])
  })

  test('gives up an upload whose part keeps failing, so its room is freed', async () => {
    const fetching = storageInParts((url) => url.endsWith('partNumber=2'))

    vi.stubGlobal('fetch', fetching)
    vi.stubGlobal('setTimeout', atOnce)

    const seen = watching()

    await upload(
      { files: film },
      seen.handlers,
      null,
      new AbortController().signal,
    )

    const gaveUp = fetching.mock.calls.filter(
      ([, asked]) => asked?.method === 'DELETE',
    )

    expect(gaveUp.length).toBe(3)
    expect(gaveUp[0][0]).toBe('/uploads/direct/ticket-1')
    expect(seen.sent).toEqual([])
    expect(seen.failures.map(({ path }) => path)).toEqual(['film.bin'])
  })

  test('stops the parts still on their way when one part fails for good', async () => {
    const waiting: AbortSignal[] = []
    const inner = storageInParts((url) => url.endsWith('partNumber=2'))
    const fetching = vi.fn((url: string, asked?: RequestInit) => {
      if (!url.endsWith('partNumber=1') && !url.endsWith('partNumber=3'))
        return inner(url, asked)

      const signal = asked?.signal as AbortSignal

      waiting.push(signal)

      return new Promise((_resolve, reject) =>
        signal.addEventListener('abort', () => reject(new Error('stopped'))),
      )
    })

    vi.stubGlobal('fetch', fetching)
    vi.stubGlobal('setTimeout', atOnce)

    const seen = watching()

    await upload(
      { files: film },
      seen.handlers,
      null,
      new AbortController().signal,
    )

    expect(waiting.length).toBeGreaterThan(0)
    expect(waiting.every((signal) => signal.aborted)).toBe(true)
    expect(seen.failures.map(({ path }) => path)).toEqual(['film.bin'])
  })

  test.each([
    [
      'storage that is not direct',
      { ok: true, status: 200, body: { direct: false } },
    ],
    [
      'a server from before direct uploads',
      { ok: false, status: 404, body: null },
    ],
  ])('takes the ordinary path for %s', async (_name, first) => {
    const fetching = vi.fn(async (url: string) =>
      url === '/uploads/direct'
        ? { ok: first.ok, status: first.status, json: async () => first.body }
        : { ok: true, status: 202, json: async () => ({}) },
    )

    vi.stubGlobal('fetch', fetching)

    const seen = watching()

    await upload(
      { files: batch(1) },
      seen.handlers,
      null,
      new AbortController().signal,
    )

    expect(fetching.mock.calls.map(([url]) => url)).toEqual([
      '/uploads/direct',
      '/uploads',
    ])
    expect(seen.sent).toEqual(['file-0.txt'])
  })
})
