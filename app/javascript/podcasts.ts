import type { EpisodeFieldsFragment, PodcastCardFragment } from 'xixo'
import type { Playable } from './music'

const FINISHED = -1

type Listened = NonNullable<Playable['episode']>

export interface Kept {
  seconds: number
  seen: Set<number>
}

function told(episode: Listened): number {
  return episode.finished ? FINISHED : episode.place
}

export function placeOf(episode: Listened, kept?: Kept): number {
  return kept?.seen.has(told(episode)) ? kept.seconds : episode.place
}

export function keptAt(
  episode: Listened,
  seconds: number,
  finished: boolean,
  kept?: Kept,
): Kept {
  const seen = new Set(kept?.seen)
  seen.add(told(episode)).add(finished ? FINISHED : seconds)

  return { seconds, seen }
}

export function isLink(typed: string): boolean {
  return /^(?:\w+:\/\/\S+|[\w-]+(?:\.[\w-]+)+(?:[/?:]\S*)?)$/.test(typed)
}

export function named<Show extends { title: string; author?: string | null }>(
  shows: Show[],
  typed: string,
): Show[] {
  const words = typed.toLowerCase().split(/\s+/).filter(Boolean)

  return shows.filter((show) => {
    const held = `${show.title} ${show.author ?? ''}`.toLowerCase()
    return words.every((word) => held.includes(word))
  })
}

export const SPEEDS = [1, 1.25, 1.5, 1.75, 2]

export function nextSpeed(now: number): number {
  return SPEEDS[(SPEEDS.indexOf(now) + 1) % SPEEDS.length]
}

export function playableEpisode(
  episode: EpisodeFieldsFragment,
  podcast: PodcastCardFragment,
): Playable | null {
  if (!episode.audio) return null

  return {
    id: `episode-${episode.id}`,
    title: episode.title,
    artist: podcast.title,
    album: null,
    albumKey: null,
    art: podcast.artUrl ?? null,
    url: episode.audio.contentUrl,
    episode: {
      id: episode.id,
      podcastId: podcast.id,
      place: episode.place,
      finished: episode.finished,
    },
  }
}

export function spoken(seconds: number): string {
  const minutes = Math.max(1, Math.round(seconds / 60))
  if (minutes < 60) return `${minutes} min`

  const rest = minutes % 60
  return rest === 0
    ? `${Math.floor(minutes / 60)} hr`
    : `${Math.floor(minutes / 60)} hr ${rest} min`
}

export function listened(episode: EpisodeFieldsFragment): string | null {
  if (episode.finished) return 'Finished'
  if (episode.place < 1) return episode.seconds ? spoken(episode.seconds) : null

  return episode.seconds && episode.seconds > episode.place
    ? `${spoken(episode.seconds - episode.place)} left`
    : `${spoken(episode.place)} in`
}
