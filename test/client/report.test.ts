import { afterEach, describe, expect, test, vi } from 'vitest'
import {
  createReporter,
  framesOf,
  platformOf,
  screenOf,
  watch,
} from '../../app/javascript/report'

const failing = (message: string, name = 'TypeError', stack?: string) => {
  const error = new Error(message)
  error.name = name
  if (stack !== undefined) error.stack = stack
  return error
}

afterEach(() => window.history.replaceState(null, '', '/'))

describe('error reports', () => {
  test('name the route as a pattern, without ids or search words', async () => {
    const send = vi.fn(async () => 1)
    window.history.replaceState(null, '', '/items/4821?q=my+diary')

    const sent = await createReporter(send).tell(
      failing('no my diary at https://host.example/items/4821'),
    )
    const [[[report]]] = send.mock.calls as unknown as [
      [[Record<string, unknown>]],
    ]

    expect(sent).toBe(true)
    expect(report.screen).toBe('/items/:id')
    expect(report.message).toBe('no [left out] at [address]')
    expect(screenOf('/podcasts/9')).toBe('/podcasts/:id')
    expect(screenOf('/my-list')).toBe('/:slug')
    expect(screenOf('/a/b/c/d')).toBe('/*')
  })

  test('count repeats, and stop at twenty different errors', async () => {
    const send = vi.fn(async (reports: { times: number }[]) => reports.length)
    const reporter = createReporter(send)

    for (let index = 0; index < 25; index += 1) {
      reporter.caught(failing(`broke ${index}`, 'Error', ''))
      reporter.caught(failing(`broke ${index}`, 'Error', ''))
    }
    await reporter.flush()

    expect(send.mock.calls[0][0]).toHaveLength(20)
    expect(send.mock.calls[0][0][0].times).toBe(2)
    expect(await reporter.tell(failing('another', 'Error', ''))).toBe(false)
  })

  test('leave out what is part of normal use', async () => {
    const send = vi.fn(async () => 1)
    const reporter = createReporter(send)

    reporter.caught(failing('Failed to fetch'))
    reporter.caught(failing('Load failed'))
    reporter.caught(failing('stopped', 'AbortError'))
    reporter.caught(
      failing(
        'x',
        'Error',
        'Error: x\n at a (chrome-extension://abc/b.js:1:2)',
      ),
    )

    expect(await reporter.flush()).toBe(false)
    expect(send).not.toHaveBeenCalled()
  })

  test('drop a report that could not be sent', async () => {
    const reporter = createReporter(async () => {
      throw new Error('away')
    })

    expect(await reporter.tell(failing('x'))).toBe(false)
    expect(await reporter.flush()).toBe(false)
  })

  test('are taken from errors nobody handled', async () => {
    const send = vi.fn(async () => 1)
    const reporter = createReporter(send)
    const stop = watch(reporter)

    window.dispatchEvent(
      new ErrorEvent('error', { error: failing('nobody caught this') }),
    )
    await reporter.flush()
    stop()

    expect(send).toHaveBeenCalledOnce()
  })

  test('read the frames of every browser', () => {
    expect(
      framesOf(
        'TypeError: x\n    at Page (https://h.example/a.js:1:20)\n    at https://h.example/a.js:2:5',
      ),
    ).toEqual([
      {
        file: 'https://h.example/a.js',
        line: 1,
        column: 20,
        function: 'Page',
      },
      { file: 'https://h.example/a.js', line: 2, column: 5 },
    ])
    expect(framesOf('Page@https://h.example/a.js:1:20')).toHaveLength(1)
  })

  test('keep major versions only', () => {
    expect(
      platformOf(
        'Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.1 Mobile/15E148 Safari/604.1',
      ),
    ).toBe('Safari 26, iOS 26')
  })
})
