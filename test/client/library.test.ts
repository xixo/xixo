import { describe, expect, test } from 'vitest'
import type { AlbumCardFragment, SongFragment } from 'xixo'
import {
  albumLetter,
  albumsBy,
  artistsIn,
  once,
  shelved,
  sorted,
} from '../../app/javascript/library'

const album = (
  key: string,
  title: string,
  artist: string | null = null,
  year: number | null = null,
) =>
  ({
    key,
    title,
    artist,
    year,
    trackCount: 1,
    artUrl: null,
    cover: null,
  }) as AlbumCardFragment

const albums = [
  album('1', 'Zebra', 'The Beatles', 1969),
  album('2', 'Älgar', 'beatles', 1965),
  album('3', '10,000 Days', 'Tool', 2006),
  album('4', 'Homogenic', 'Björk', 1997),
  album('5', 'Debut', 'bjork', 1993),
  album('singles', 'Singles'),
]

const song = (id: string, title: string, seconds = 200, gone = false) =>
  ({
    id,
    title,
    artist: 'Björk',
    album: 'Debut',
    albumKey: 'k',
    number: 1,
    disc: 1,
    seconds,
    feed: {
      id: `f${id}`,
      thumbnailUrl: null,
      references: [
        {
          id: `r${id}`,
          role: 'original',
          contentType: 'audio/flac',
          contentUrl: `/${id}`,
          goneAt: gone ? '2026-01-01' : null,
        },
      ],
    },
  }) as SongFragment

const keys = (held: { key: string }[]) => held.map(({ key }) => key)

describe('the music library', () => {
  test('sorts albums, with whatever is missing at the end', () => {
    expect(keys(sorted(albums, 'artist'))).toEqual([
      '2',
      '1',
      '5',
      '4',
      '3',
      'singles',
    ])
    expect(keys(sorted(albums, 'title'))).toEqual([
      '2',
      '5',
      '4',
      'singles',
      '1',
      '3',
    ])
    expect(keys(sorted(albums, 'newest'))).toEqual([
      '3',
      '4',
      '5',
      '1',
      '2',
      'singles',
    ])
  })

  test('shelves follow the order', () => {
    const letters = (order: 'artist' | 'newest') =>
      shelved(sorted(albums, order), albumLetter(order)).map(
        ({ letter }) => letter,
      )

    expect(letters('artist')).toEqual(['B', 'T', '#'])
    expect(letters('newest')).toEqual(['2000', '1990', '1960', '–'])
  })

  test("an artist's picture is a real cover before a waveform", () => {
    const drawn = {
      ...album('new', 'New', 'Low', 2020),
      cover: { id: '1', thumbnailUrl: '/wave.png' },
    } as AlbumCardFragment
    const covered = {
      ...album('old', 'Old', 'Low', 1999),
      artUrl: '/albums/old/cover',
    } as AlbumCardFragment

    expect(artistsIn([drawn, covered])[0].art).toBe('/albums/old/cover')
    expect(artistsIn([drawn])[0].art).toBe('/wave.png')
  })

  test('lists an artist once, however the name is spelled', () => {
    expect(artistsIn(albums).map(({ name }) => name)).toEqual([
      'The Beatles',
      'beatles',
      'Björk',
      'Tool',
    ])
    expect(keys(albumsBy('BJÖRK', albums))).toEqual(['4', '5'])
  })

  test('lists two copies of a song once, and keeps one that plays', () => {
    const songs = [
      song('1', 'Crying', 200, true),
      song('2', 'crying', 201),
      song('3', 'Venus'),
      song('4', 'Crying', 400),
    ]

    expect(once(songs).map(({ id }) => id)).toEqual(['2', '3', '4'])
    expect(once(songs, '1').map(({ id }) => id)).toEqual(['1', '3', '4'])
  })
})
