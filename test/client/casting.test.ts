import { describe, expect, test, vi } from 'vitest'
import { castFrom, linked, remoteOf } from '../../app/javascript/casting'

function media(src: string, remote: object | null) {
  const made = document.createElement('video')
  let held = src

  Object.defineProperty(made, 'src', {
    get: () => held,
    set: (next: string) => {
      held = next
    },
  })
  Object.defineProperty(made, 'currentSrc', { get: () => held })
  Object.defineProperty(made, 'paused', { get: () => true })
  Object.defineProperty(made, 'remote', { value: remote ?? undefined })

  return made
}

function client(url: string | null) {
  const query = vi.fn(() => ({
    toPromise: () =>
      Promise.resolve({
        data: {
          castLinks: url ? [{ path: '/', url, contentType: 'video/mp4' }] : [],
        },
      }),
  }))

  return { query } as never as Parameters<typeof castFrom>[1] & {
    query: typeof query
  }
}

describe('casting from the web', () => {
  test('a browser without a cast picker offers nothing', async () => {
    const made = media('/references/1/content', null)

    expect(remoteOf(made)).toBeNull()
    expect(
      await castFrom(made, client('/cast/video.mp4?token=t'), '/x'),
    ).toMatch(/cannot play on another screen/)
  })

  test('the file is swapped for a link a TV can open, at the same place, before the picker opens', async () => {
    const order: string[] = []
    const remote = {
      state: 'disconnected',
      prompt: vi.fn(() => {
        order.push(made.src)
        return Promise.resolve()
      }),
    }
    const made = media('/references/1/content', remote)
    made.currentTime = 42
    const asked = client('/cast/video.mp4?token=t')

    expect(await castFrom(made, asked, '/references/1/content')).toBeNull()
    expect(order).toEqual([`${window.location.origin}/cast/video.mp4?token=t`])
    expect(linked(made)).toBe(true)
    expect(made.currentTime).toBe(42)

    await castFrom(made, asked, '/references/1/content')
    expect(asked.query).toHaveBeenCalledTimes(1)
    expect(remote.prompt).toHaveBeenCalledTimes(2)
  })

  test('a file xixo will not link says so, and the picker stays closed', async () => {
    const remote = { state: 'disconnected', prompt: vi.fn() }
    const made = media('/references/1/content', remote)

    expect(await castFrom(made, client(null), '/references/1/content')).toMatch(
      /could not make a link/,
    )
    expect(remote.prompt).not.toHaveBeenCalled()
    expect(made.src).toBe('/references/1/content')
  })

  test('a picker the browser refused asks for a second press', async () => {
    const refused = Object.assign(new Error('no gesture'), {
      name: 'NotAllowedError',
    })
    const remote = {
      state: 'disconnected',
      prompt: vi.fn(() => Promise.reject(refused)),
    }
    const made = media('/cast/video.mp4?token=t', remote)

    expect(await castFrom(made, client(null), '/x')).toMatch(
      /Press the button again/,
    )
  })
})
