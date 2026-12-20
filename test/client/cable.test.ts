import { adapters } from '@rails/actioncable'
import { createClient, gql } from '@urql/core'
import { afterEach, expect, test, vi } from 'vitest'
import { actionCableExchange } from '../../web/src/actioncable/index'

class FakeSocket {
  static OPEN = 1
  static CLOSED = 3
  static last: FakeSocket
  readyState = 1
  protocol = 'actioncable-v1-json'
  sent: { command: string; identifier: string }[] = []
  onmessage?: (event: { data: string }) => void

  constructor() {
    FakeSocket.last = this
  }

  send(data: string) {
    this.sent.push(JSON.parse(data))
  }

  close() {
    this.readyState = 3
  }

  hears(payload: unknown) {
    this.onmessage?.({ data: JSON.stringify(payload) })
  }
}

const real = adapters.WebSocket

afterEach(() => {
  adapters.WebSocket = real
})

const PROGRESSED = gql`
  subscription Progressed($id: ID) {
    analysisProgressed(id: $id) {
      id
    }
  }
`

test('an update reaches only the subscription it was sent to', async () => {
  adapters.WebSocket = FakeSocket as unknown as typeof WebSocket

  const client = createClient({
    url: 'http://xixo.test/graphql',
    preferGetMethod: false,
    exchanges: [actionCableExchange({ url: 'ws://xixo.test/cable' })],
  })
  const one: unknown[] = []
  const every: unknown[] = []

  const watchingOne = client
    .subscription(PROGRESSED, { id: '1' })
    .subscribe((result) => one.push(result.data))
  const watchingEvery = client
    .subscription(PROGRESSED, {})
    .subscribe((result) => every.push(result.data))

  await vi.waitFor(() => expect(FakeSocket.last).toBeDefined())
  const socket = FakeSocket.last
  socket.hears({ type: 'welcome' })

  const opened = [
    ...new Set(
      socket.sent
        .filter((sent) => sent.command === 'subscribe')
        .map((sent) => sent.identifier),
    ),
  ]
  expect(opened).toHaveLength(2)

  socket.hears({
    identifier: opened[1],
    message: {
      result: { data: { analysisProgressed: { id: '2' } } },
      more: true,
    },
  })

  expect(every).toEqual([{ analysisProgressed: { id: '2' } }])
  expect(one).toEqual([])

  watchingOne.unsubscribe()
  expect(socket.sent.at(-1)).toMatchObject({
    command: 'unsubscribe',
    identifier: opened[0],
  })
  watchingEvery.unsubscribe()
})
