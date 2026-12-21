import type { Playable } from './music'

export const ENOUGH = 240
const GAP = 2

export interface Heard {
  key: string
  track: Playable
  startedAt: string
  seconds: number
  at: number
}

export function heardFrom(track: Playable, at = 0): Heard {
  return {
    key: crypto.randomUUID(),
    track,
    startedAt: new Date().toISOString(),
    seconds: 0,
    at,
  }
}

export function moved(heard: Heard, at: number): Heard {
  const step = at - heard.at
  const seconds = step > 0 && step <= GAP ? heard.seconds + step : heard.seconds
  return { ...heard, seconds, at }
}

export function counts(seconds: number, length: number) {
  if (seconds <= 0) return false
  const half = Number.isFinite(length) && length > 0 ? length / 2 : ENOUGH
  return seconds >= Math.min(half, ENOUGH)
}

export function playOf(heard: Heard, length: number, finished: boolean) {
  const { track } = heard
  return {
    key: heard.key,
    ...(track.episode
      ? { episodeId: track.episode.id }
      : { trackId: track.id }),
    startedAt: heard.startedAt,
    seconds: Math.round(heard.seconds * 10) / 10,
    length: Number.isFinite(length) ? length : null,
    finished,
  }
}
