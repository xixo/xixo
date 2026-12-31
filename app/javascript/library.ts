import type { AlbumCardFragment, SongFragment } from 'xixo'
import { artOf } from './music'

export type Order = 'artist' | 'title' | 'newest' | 'oldest'

export const ORDERS: Record<Order, string> = {
  artist: 'Artist',
  title: 'Title',
  newest: 'Newest',
  oldest: 'Oldest',
}

export interface Artist {
  id: string
  name: string
  art: string | null
  albums: AlbumCardFragment[]
}

export interface Shelf<Item> {
  letter: string
  items: Item[]
}

const OTHER = '#'
const UNDATED = '–'
const ALIKE = 3

export function folded(name: string): string {
  return name.normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase().trim()
}

function filed(name: string): string {
  return folded(name).replace(/^the /, '')
}

export function letterOf(name: string): string {
  const first = filed(name).charAt(0)
  return /[a-z]/.test(first) ? first.toUpperCase() : OTHER
}

function byName(one: string, other: string): number {
  const numbered =
    Number(letterOf(one) === OTHER) - Number(letterOf(other) === OTHER)
  return (
    numbered ||
    filed(one).localeCompare(filed(other), undefined, { numeric: true })
  )
}

function byArtist(one: AlbumCardFragment, other: AlbumCardFragment): number {
  if (!one.artist || !other.artist) {
    return (
      Number(!one.artist) - Number(!other.artist) ||
      byName(one.title, other.title)
    )
  }

  return (
    byName(one.artist, other.artist) ||
    (one.year ?? 9999) - (other.year ?? 9999) ||
    byName(one.title, other.title)
  )
}

function byYear(way: 1 | -1) {
  return (one: AlbumCardFragment, other: AlbumCardFragment): number => {
    if (!one.year || !other.year) {
      return (
        Number(!one.year) - Number(!other.year) ||
        byName(one.title, other.title)
      )
    }

    return way * (one.year - other.year) || byName(one.title, other.title)
  }
}

const COMPARE: Record<
  Order,
  (one: AlbumCardFragment, other: AlbumCardFragment) => number
> = {
  artist: byArtist,
  title: (one, other) => byName(one.title, other.title),
  newest: byYear(-1),
  oldest: byYear(1),
}

export function sorted(
  albums: AlbumCardFragment[],
  order: Order,
): AlbumCardFragment[] {
  return [...albums].sort(COMPARE[order])
}

export function shelved<Item>(
  items: Item[],
  letter: (item: Item) => string,
): Shelf<Item>[] {
  const shelves = new Map<string, Item[]>()
  for (const item of items) {
    const name = letter(item)
    shelves.set(name, [...(shelves.get(name) ?? []), item])
  }

  return [...shelves].map(([name, held]) => ({ letter: name, items: held }))
}

export function albumLetter(order: Order) {
  return (album: AlbumCardFragment): string => {
    if (order === 'title') return letterOf(album.title)
    if (order === 'artist') return album.artist ? letterOf(album.artist) : OTHER
    return album.year ? String(Math.floor(album.year / 10) * 10) : UNDATED
  }
}

export function lately(
  albums: AlbumCardFragment[],
  by: 'playedAt' | 'addedAt',
  most = 12,
): AlbumCardFragment[] {
  return albums
    .filter((album) => album[by])
    .sort((one, other) => String(other[by]).localeCompare(String(one[by])))
    .slice(0, most)
}

export function seedOf(text: string): number {
  let seed = 5381
  for (const letter of text) {
    seed = (Math.imul(seed, 33) + (letter.codePointAt(0) ?? 0)) >>> 0
  }

  return seed % 360
}

export function initialsOf(name: string): string {
  const words = name.split(/\s+/).filter((word) => /^[\p{L}\p{N}]/u.test(word))
  const kept =
    words.length > 1 && ['the', 'a', 'an'].includes(words[0].toLowerCase())
      ? words.slice(1)
      : words

  return kept
    .slice(0, 2)
    .map((word) => [...word][0].toUpperCase())
    .join('')
}

export function artistsIn(albums: AlbumCardFragment[]): Artist[] {
  const held = new Map<string, AlbumCardFragment[]>()
  for (const album of albums) {
    const id = folded(album.artist ?? '')
    if (id) held.set(id, [...(held.get(id) ?? []), album])
  }

  return [...held]
    .map(([id, theirs]) => ({
      id,
      name: theirs[0].artist ?? id,
      art:
        theirs.map((album) => album.artUrl).find(Boolean) ??
        theirs.map(artOf).find(Boolean) ??
        null,
      albums: sorted(theirs, 'newest'),
    }))
    .sort((one, other) => byName(one.name, other.name))
}

export function albumsBy(
  name: string,
  albums: AlbumCardFragment[],
): AlbumCardFragment[] {
  const id = folded(name)
  return sorted(
    albums.filter((album) => folded(album.artist ?? '') === id),
    'newest',
  )
}

export function songsBy(name: string, songs: SongFragment[]): SongFragment[] {
  const id = folded(name)
  return songs.filter((song) => folded(song.artist ?? '') === id)
}

export function artistPath(name: string): string {
  return `/music/artist/${encodeURIComponent(name)}`
}

function available(song: SongFragment): boolean {
  return song.feed.references.some(
    (file) =>
      file.role === 'original' &&
      file.contentType?.startsWith('audio/') &&
      !file.goneAt,
  )
}

function alike(one: SongFragment, other: SongFragment): boolean {
  if (!one.seconds || !other.seconds) return true
  return Math.abs(one.seconds - other.seconds) <= ALIKE
}

export function once(songs: SongFragment[], wanted?: string): SongFragment[] {
  const kept: SongFragment[] = []
  const places = new Map<string, number>()

  for (const song of songs) {
    const name = JSON.stringify([
      song.albumKey,
      song.disc ?? 1,
      song.number,
      folded(song.title),
      folded(song.artist ?? ''),
    ])
    const place = song.albumKey ? places.get(name) : undefined

    if (place === undefined || !alike(kept[place], song)) {
      places.set(name, kept.length)
      kept.push(song)
    } else if (
      kept[place].id !== wanted &&
      (song.id === wanted || (available(song) && !available(kept[place])))
    ) {
      kept[place] = song
    }
  }

  return kept
}
