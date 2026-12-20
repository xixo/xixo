import type { Consumer } from '@rails/actioncable'
import { afterEach, beforeEach, expect, test, vi } from 'vitest'
import {
  AskLine,
  type LineState,
  packed,
  unpacked,
} from '../../app/javascript/askLine'

interface Line {
  params: { channel: string; ticket: string }
  sent: [string, Record<string, unknown>?][]
  left: boolean
  connected: () => void
  disconnected: () => void
  received: (said: unknown) => void
}

let lines: Line[]
let states: [LineState, string?][]
let shown: string
let tickets: number

const bytes = (text: string) => new TextEncoder().encode(text)

const consumer = {
  disconnect: () => {},
  subscriptions: {
    create: (params: Line['params'], hooks: Partial<Line>) => {
      const line = { params, sent: [], left: false, ...hooks } as Line
      lines.push(line)

      return {
        perform: (act: string, data?: Record<string, unknown>) =>
          line.sent.push([act, data]),
        unsubscribe: () => {
          line.left = true
        },
      }
    },
  },
} as unknown as Consumer

const asking = (ticket = async () => `ticket-${++tickets}`) =>
  new AskLine({
    consumer,
    ticket,
    size: () => ({ cols: 80, rows: 24 }),
    onStart: () => {
      shown = ''
    },
    onData: (held, done) => {
      shown += new TextDecoder().decode(held)
      done()
    },
    onState: (state, why) => states.push([state, why]),
  })

const data = (seq: number, text: string) => ({
  event: 'data',
  seq,
  data: packed(bytes(text)),
})

beforeEach(() => {
  vi.useFakeTimers()
  lines = []
  states = []
  shown = ''
  tickets = 0
})

afterEach(() => vi.useRealTimers())

test('it opens with a ticket, sends typing in order, and says how much it showed', async () => {
  const line = asking()
  await line.open()
  lines[0].connected()
  line.type('é')
  line.type('x'.repeat(20_000))
  lines[0].received(data(0, 'hello'))
  vi.advanceTimersByTime(100)

  expect(lines[0].params).toEqual({ channel: 'AskChannel', ticket: 'ticket-1' })
  const [open, ...typed] = lines[0].sent
  expect(open).toEqual(['open', { cols: 80, rows: 24 }])
  expect(typed.map(([act, held]) => [act, held?.seq])).toEqual([
    ['type', 0],
    ['type', 1],
    ['type', 2],
    ['taken', undefined],
  ])
  expect(new TextDecoder().decode(unpacked(String(typed[0][1]?.data)))).toBe(
    'é',
  )
  expect(typed[3][1]).toEqual({ taken: 5 })
})

test('output that arrives out of order or twice is shown once, in order', async () => {
  await asking().open()
  lines[0].connected()
  lines[0].received(data(1, 'b'))
  lines[0].received(data(0, 'a'))
  lines[0].received(data(1, 'b'))
  lines[0].received(data(2, 'c'))

  expect(shown).toBe('abc')
})

test('lost output opens the session again from the start', async () => {
  await asking().open()
  lines[0].connected()
  lines[0].received(data(1, 'b'))
  await vi.advanceTimersByTimeAsync(5000)

  expect(lines[0].left).toBe(true)
  expect(lines).toHaveLength(2)
  expect(lines[1].params.ticket).toBe('ticket-2')
  lines[1].connected()
  lines[1].received(data(0, 'ab'))
  expect(shown).toBe('ab')
})

test('it renews its ticket, and connects again when the connection drops', async () => {
  await asking().open()
  lines[0].connected()
  await vi.advanceTimersByTimeAsync(60_000)
  expect(lines[0].sent).toContainEqual(['renew', { ticket: 'ticket-2' }])

  lines[0].disconnected()
  expect(states.at(-1)?.[0]).toBe('away')
  await vi.advanceTimersByTimeAsync(1000)
  expect(lines).toHaveLength(2)
})

test('a session that moved or was refused stays closed until asked for', async () => {
  const line = asking()
  await line.open()
  lines[0].connected()
  lines[0].received({ event: 'moved' })
  await vi.advanceTimersByTimeAsync(60_000)
  expect(states.at(-1)).toEqual(['moved', undefined])
  expect(lines).toHaveLength(1)

  await line.open()
  lines[1].connected()
  lines[1].received({ event: 'refused', error: 'asking is off' })
  expect(states.at(-1)).toEqual(['refused', 'asking is off'])
})

test('a ticket that is refused says why', async () => {
  await asking(async () => {
    throw new Error('box is offline')
  }).open()

  expect(states.at(-1)).toEqual(['refused', 'box is offline'])
  expect(lines).toHaveLength(0)
})

test('a question goes along once, and not again when it connects again', async () => {
  const line = new AskLine({
    consumer,
    question: 'what broke?',
    session: 'past',
    onKept: (feed) => states.push(['open', feed]),
    ticket: async () => 'ticket',
    size: () => ({ cols: 80, rows: 24 }),
    onStart: () => {},
    onData: () => {},
    onState: () => {},
  })
  await line.open()
  lines[0].connected()
  lines[0].disconnected()
  await vi.advanceTimersByTimeAsync(1000)
  lines[1].connected()

  expect(lines[0].sent[0][1]).toMatchObject({
    question: 'what broke?',
    session: 'past',
  })
  expect(lines[1].sent[0][1]).toEqual({ cols: 80, rows: 24 })

  lines[1].received({ event: 'kept', feed: '7' })
  expect(states.at(-1)).toEqual(['open', '7'])
})
