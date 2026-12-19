export type Repeats = 'off' | 'all' | 'one'

export interface Queue<Item> {
  source: Item[]
  order: number[]
  index: number
  shuffled: boolean
  repeats: Repeats
}

export const AFTER: Record<Repeats, Repeats> = {
  off: 'all',
  all: 'one',
  one: 'off',
}

export function emptyQueue<Item>(): Queue<Item> {
  return { source: [], order: [], index: 0, shuffled: false, repeats: 'off' }
}

export function currentOf<Item>(queue: Queue<Item>): Item | null {
  return queue.source[queue.order[queue.index]] ?? null
}

export function itemsOf<Item>(queue: Queue<Item>): Item[] {
  return queue.order.map((place) => queue.source[place])
}

export function nextOf(queue: Queue<unknown>): number | null {
  if (queue.index + 1 < queue.order.length) return queue.index + 1

  return queue.repeats === 'all' && queue.order.length > 0 ? 0 : null
}

export function previousOf(queue: Queue<unknown>): number | null {
  if (queue.index > 0) return queue.index - 1

  return queue.repeats === 'all' && queue.order.length > 1
    ? queue.order.length - 1
    : null
}

export function loaded<Item>(
  queue: Queue<Item>,
  source: Item[],
  at: number | null,
): Queue<Item> {
  const order = source.map((_, place) => place)
  if (!queue.shuffled) return { ...queue, source, order, index: at ?? 0 }

  const first = at ?? Math.floor(Math.random() * source.length)

  return { ...queue, source, order: mixed(order, first), index: 0 }
}

export function shuffled<Item>(queue: Queue<Item>): Queue<Item> {
  const now = queue.order[queue.index] ?? 0
  const plain = queue.source.map((_, place) => place)

  return queue.shuffled
    ? { ...queue, shuffled: false, order: plain, index: now }
    : { ...queue, shuffled: true, order: mixed(plain, now), index: 0 }
}

function mixed(places: number[], first: number): number[] {
  const rest = places.filter((place) => place !== first)

  for (let end = rest.length - 1; end > 0; end -= 1) {
    const other = Math.floor(Math.random() * (end + 1))
    const held = rest[end]
    rest[end] = rest[other]
    rest[other] = held
  }

  return places.length > 0 ? [first, ...rest] : []
}
