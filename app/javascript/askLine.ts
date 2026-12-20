import { type Consumer, createConsumer } from '@rails/actioncable'

export type LineState =
  | 'opening'
  | 'open'
  | 'away'
  | 'moved'
  | 'ended'
  | 'refused'

export interface Size {
  cols: number
  rows: number
}

interface Said {
  event: 'data' | 'moved' | 'ended' | 'refused' | 'lapsed' | 'kept'
  seq?: number
  data?: string
  error?: string
  feed?: string
}

interface Asking {
  ticket: () => Promise<string>
  size: () => Size
  question?: string
  session?: string
  onStart: () => void
  onData: (bytes: Uint8Array, shown: () => void) => void
  onState: (state: LineState, why?: string) => void
  onKept?: (feedId: string) => void
  consumer?: Consumer
}

const PIECE = 16 * 1024
const RENEWED_EVERY = 60_000
const HEARD_EVERY = 20_000
const LOST_AFTER = 3000
const TAKEN_EVERY = 100
const MOST_WAIT = 15_000

export function packed(bytes: Uint8Array): string {
  let held = ''
  for (const byte of bytes) held += String.fromCharCode(byte)

  return btoa(held)
}

export function unpacked(text: string): Uint8Array {
  return Uint8Array.from(atob(text), (letter) => letter.charCodeAt(0))
}

export class AskLine {
  private readonly consumer: Consumer
  private line: ReturnType<Consumer['subscriptions']['create']> | null = null
  private closed = false
  private attempt = 0
  private first: { question?: string; session?: string }
  private tries = 0
  private typed = 0
  private next = 0
  private early = new Map<number, Uint8Array>()
  private taken = 0
  private told = 0
  private retry?: number
  private lost?: number
  private telling?: number
  private beats: number[] = []

  constructor(private readonly asking: Asking) {
    this.consumer = asking.consumer ?? createConsumer()
    this.first = { question: asking.question, session: asking.session }
  }

  async open() {
    const attempt = ++this.attempt
    this.hangUp()
    if (this.tries === 0) this.asking.onState('opening')

    let ticket: string
    try {
      ticket = await this.asking.ticket()
    } catch (error) {
      if (attempt !== this.attempt || this.closed) return
      this.asking.onState(
        'refused',
        error instanceof Error ? error.message : undefined,
      )
      return
    }
    if (attempt !== this.attempt || this.closed) return

    this.typed = 0
    this.next = 0
    this.early.clear()
    this.taken = 0
    this.told = 0

    const current = (act: () => void) => () => {
      if (attempt === this.attempt && !this.closed) act()
    }
    let opened = false

    this.line = this.consumer.subscriptions.create(
      { channel: 'AskChannel', ticket },
      {
        connected: current(() => {
          if (opened) return
          opened = true
          this.tries = 0
          this.asking.onStart()
          this.line?.perform('open', {
            ...this.asking.size(),
            ...this.first,
          })
          this.first = {}
          this.beat()
          this.asking.onState('open')
        }),
        disconnected: current(() => this.again()),
        rejected: current(() => this.again()),
        received: (said: Said) => {
          if (attempt === this.attempt && !this.closed) this.hear(said)
        },
      },
    )
  }

  type(text: string) {
    this.send(new TextEncoder().encode(text))
  }

  typeBinary(text: string) {
    this.send(Uint8Array.from(text, (letter) => letter.charCodeAt(0) & 255))
  }

  size(size: Size) {
    this.line?.perform('size', { ...size })
  }

  finish() {
    this.line?.perform('finish')
  }

  close() {
    this.closed = true
    this.attempt++
    this.hangUp()
    this.consumer.disconnect()
  }

  private send(bytes: Uint8Array) {
    for (let at = 0; at < bytes.length; at += PIECE)
      this.line?.perform('type', {
        seq: this.typed++,
        data: packed(bytes.subarray(at, at + PIECE)),
      })
  }

  private hear(said: Said) {
    if (said.event === 'lapsed') return this.again()
    if (said.event === 'moved') return this.stop('moved')
    if (said.event === 'refused') return this.stop('refused', said.error)
    if (said.event === 'ended') return this.stop('ended')
    if (said.event === 'kept') {
      if (said.feed) this.asking.onKept?.(said.feed)
      return
    }
    if (said.seq === undefined || said.seq < this.next) return

    this.early.set(said.seq, unpacked(said.data ?? ''))
    this.show()

    window.clearTimeout(this.lost)
    if (this.early.size > 0)
      this.lost = window.setTimeout(() => this.again(), LOST_AFTER)
  }

  private show() {
    const attempt = this.attempt

    for (;;) {
      const bytes = this.early.get(this.next)
      if (!bytes) return

      this.early.delete(this.next++)
      this.asking.onData(bytes, () => {
        if (attempt !== this.attempt) return
        this.taken += bytes.length
        this.telling ??= window.setTimeout(() => this.tell(), TAKEN_EVERY)
      })
    }
  }

  private tell() {
    this.telling = undefined
    if (this.taken === this.told) return

    this.told = this.taken
    this.line?.perform('taken', { taken: this.taken })
  }

  private beat() {
    this.beats = [
      window.setInterval(
        () => this.line?.perform('taken', { taken: this.taken }),
        HEARD_EVERY,
      ),
      window.setInterval(() => this.renew(), RENEWED_EVERY),
    ]
  }

  private async renew() {
    const line = this.line

    try {
      const ticket = await this.asking.ticket()
      if (line === this.line) line?.perform('renew', { ticket })
    } catch {
      return
    }
  }

  private again() {
    this.attempt++
    this.hangUp()
    this.asking.onState('away')
    const wait = Math.min(1000 * 2 ** this.tries++, MOST_WAIT)
    this.retry = window.setTimeout(() => this.open(), wait)
  }

  private stop(state: LineState, why?: string) {
    this.attempt++
    this.hangUp()
    this.asking.onState(state, why)
  }

  private hangUp() {
    window.clearTimeout(this.retry)
    window.clearTimeout(this.lost)
    window.clearTimeout(this.telling)
    this.telling = undefined
    for (const beat of this.beats) window.clearInterval(beat)
    this.beats = []
    const line = this.line
    this.line = null
    line?.unsubscribe()
  }
}
