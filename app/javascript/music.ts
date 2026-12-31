import type { AlbumCardFragment, SongFragment } from 'xixo'
import { folded } from './library'

export interface Playable {
  id: string
  title: string
  artist: string | null
  album: string | null
  albumKey: string | null
  art: string | null
  url: string
  episode?: { id: string; podcastId: string; place: number; finished: boolean }
}

export function artOf(album: AlbumCardFragment): string | null {
  return album.artUrl ?? album.cover?.thumbnailUrl ?? null
}

export function bylineOf(album: AlbumCardFragment): string {
  return [album.artist, album.year].filter(Boolean).join(' · ')
}

export function playable(
  song: SongFragment,
  art?: string | null,
): Playable | null {
  const originals = song.feed.references.filter(
    (file) =>
      file.role === 'original' && file.contentType?.startsWith('audio/'),
  )
  const file = originals.find((held) => !held.goneAt)
  if (!file?.contentUrl) return null

  return {
    id: song.id,
    title: song.title,
    artist: song.artist ?? null,
    album: song.album ?? null,
    albumKey: song.albumKey ?? null,
    art: art ?? song.feed.thumbnailUrl ?? null,
    url: file.contentUrl,
  }
}

export function clock(seconds: number | null | undefined): string {
  if (!seconds || !Number.isFinite(seconds)) return '0:00'

  const total = Math.floor(seconds)
  const hours = Math.floor(total / 3600)
  const minutes = Math.floor((total % 3600) / 60)
  const rest = String(total % 60).padStart(2, '0')

  return hours > 0
    ? `${hours}:${String(minutes).padStart(2, '0')}:${rest}`
    : `${minutes}:${rest}`
}

export function lasting(songs: SongFragment[]): string {
  const count = songs.length === 1 ? '1 song' : `${songs.length} songs`
  const total = songs.reduce((sum, song) => sum + (song.seconds ?? 0), 0)
  const minutes = Math.round(total / 60)
  if (minutes === 0) return count

  const said =
    minutes >= 60
      ? `${Math.floor(minutes / 60)} hr ${minutes % 60} min`
      : `${minutes} min`

  return `${count} · ${said}`
}

export function matching(
  albums: AlbumCardFragment[],
  term: string,
): AlbumCardFragment[] {
  const words = folded(term).split(/\s+/).filter(Boolean)

  return albums.filter((album) => {
    const held = folded(`${album.title} ${album.artist ?? ''}`)
    return words.every((word) => held.includes(word))
  })
}
