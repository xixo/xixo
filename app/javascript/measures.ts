export interface Measure {
  name: string
  label?: string | null
  points: readonly { at: string; value: number }[]
}

export interface Bar {
  at: number
  value: number | null
  when: string
  told: string
}

export interface Chart {
  title: string
  total: string
  note: string
  bars: Bar[]
}

const HOUR = 3_600_000

export const SPANS = [
  { days: 1, label: '1 day', step: HOUR, said: 'in the past day' },
  { days: 7, label: '7 days', step: 6 * HOUR, said: 'in the past 7 days' },
  { days: 30, label: '30 days', step: 24 * HOUR, said: 'in the past 30 days' },
]

export function lasting(seconds: number) {
  if (seconds >= 90) return `${Math.round(seconds / 60).toLocaleString()} min`

  return `${seconds >= 10 ? Math.round(seconds) : Math.round(seconds * 10) / 10} s`
}

const counted = (value: number) => Math.round(value).toLocaleString()

const sum = (values: number[]) => values.reduce((all, value) => all + value, 0)

function pointsOf(measures: readonly Measure[], ...names: string[]) {
  const held = new Map<number, number>()

  for (const measure of measures) {
    if (!names.includes(measure.name)) continue
    for (const point of measure.points) {
      const at = Date.parse(point.at)
      held.set(at, (held.get(at) ?? 0) + point.value)
    }
  }

  return held
}

function secondsOf(measures: readonly Measure[]) {
  const held = new Map<number, number>()

  for (const measure of measures) {
    if (measure.name !== 'model_seconds') continue
    const calls = measures.find(
      (other) => other.name === 'model_calls' && other.label === measure.label,
    )
    for (const point of measure.points) {
      const made = calls?.points.find((other) => other.at === point.at)
      const at = Date.parse(point.at)
      held.set(at, (held.get(at) ?? 0) + point.value * (made?.value ?? 0))
    }
  }

  return held
}

export function charted(
  measures: readonly Measure[],
  days: number,
  now = Date.now(),
): Chart[] {
  const { step, said } = SPANS.find((span) => span.days === days) ?? SPANS[0]
  const last = Math.floor(now / step) * step
  const spans = Array.from(
    { length: Math.round((days * 24 * HOUR) / step) + 1 },
    (_, index) => last - (Math.round((days * 24 * HOUR) / step) - index) * step,
  )
  const when = new Intl.DateTimeFormat(undefined, {
    month: 'short',
    day: 'numeric',
    ...(days === 30 ? { timeZone: 'UTC' } : { hour: 'numeric' }),
  })
  const bars = (
    held: Map<number, number>,
    tell: (value: number) => string,
    none = 'Not counted',
  ): Bar[] =>
    spans.map((at) => {
      const value = held.get(at) ?? null

      return {
        at,
        value,
        when: when.format(at),
        told: value === null ? none : tell(value),
      }
    })

  const finished = pointsOf(measures, 'finished')
  const failed = pointsOf(measures, 'failed')
  const waiting = pointsOf(measures, 'queued', 'waiting')
  const calls = pointsOf(measures, 'model_calls')
  const spent = secondsOf(measures)
  const each = new Map(
    [...spent].flatMap(([at, seconds]) => {
      const answered = calls.get(at) ?? 0

      return answered > 0 ? [[at, seconds / answered] as const] : []
    }),
  )
  const made = sum([...calls.values()])

  return [
    {
      title: 'Files analyzed',
      total: counted(sum([...finished.values()])),
      note: said,
      bars: bars(finished, counted),
    },
    {
      title: 'Failures',
      total: counted(sum([...failed.values()])),
      note: said,
      bars: bars(failed, counted),
    },
    {
      title: 'Files waiting',
      total: waiting.size
        ? counted(waiting.get(Math.max(...waiting.keys())) ?? 0)
        : 'Not counted',
      note: 'when last counted',
      bars: bars(waiting, counted),
    },
    {
      title: 'Time for each model call',
      total: made > 0 ? lasting(sum([...spent.values()]) / made) : 'No calls',
      note: made > 0 ? `on average ${said}` : said,
      bars: bars(each, lasting, 'No calls'),
    },
  ]
}

export function modelsOf(measures: readonly Measure[]) {
  const total = (name: string, label: string) =>
    sum(
      measures
        .filter((held) => held.name === name && held.label === label)
        .flatMap((held) => held.points.map((point) => point.value)),
    )

  return measures
    .filter((held) => held.name === 'model_calls' && held.label)
    .map(({ label }) => {
      const name = label as string
      const calls = total('model_calls', name)
      const spent = secondsOf(measures.filter((held) => held.label === name))

      return {
        name,
        made: calls,
        calls: counted(calls),
        failed: counted(total('model_failures', name)),
        time: lasting(sum([...spent.values()]) / Math.max(calls, 1)),
      }
    })
    .sort((one, other) => other.made - one.made)
}
