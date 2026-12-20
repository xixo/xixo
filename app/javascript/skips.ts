export interface Stretch {
  from: number
  to: number
}

export interface Chapter {
  at: number
  title: string
}

export interface Times {
  chapters: Chapter[]
  ads: Stretch[]
  silences: Stretch[]
}

export interface Jump extends Stretch {
  kind: 'ad' | 'silence'
}

const SHORTEST = 0.4
const LATE = 1.5
const WEEK = 7 * 86_400_000

export function timedFor(times: Times, url: string): Times {
  return url.startsWith('/references/')
    ? times
    : { ...times, ads: [], silences: [] }
}

export function jumpsIn(
  times: Times | null,
  wants: { ads: boolean; silences: boolean },
): Jump[] {
  const ads = wants.ads ? (times?.ads ?? []) : []
  const quiet = wants.silences ? (times?.silences ?? []) : []
  const outside = quiet.filter(
    (held) => !ads.some((ad) => ad.from < held.to && held.from < ad.to),
  )

  return [
    ...ads.map(({ from, to }) => ({ kind: 'ad' as const, from, to })),
    ...outside.map(({ from, to }) => ({ kind: 'silence' as const, from, to })),
  ]
    .filter((jump) => jump.to - jump.from >= SHORTEST)
    .sort((one, other) => one.from - other.from)
}

export function jumpAt(
  jumps: Jump[],
  time: number,
  spared: Set<number>,
): Jump | undefined {
  return jumps.findLast(
    (jump) =>
      jump.from <= time + 0.1 &&
      time < Math.min(jump.from + LATE, jump.to) &&
      !spared.has(jump.from),
  )
}

export function chapterAt(
  chapters: Chapter[] | undefined,
  time: number,
): Chapter | undefined {
  return chapters?.findLast((chapter) => chapter.at <= time + 0.5)
}

export function toldThisWeek<
  Held extends { gist?: string | null; publishedAt?: string | null },
>(episodes: Held[], now = Date.now()): Held[] {
  return episodes.filter(
    (episode) =>
      episode.gist &&
      episode.publishedAt &&
      now - Date.parse(episode.publishedAt) < WEEK,
  )
}
