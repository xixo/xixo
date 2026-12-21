import { fireEvent, screen, within } from '@testing-library/react'
import { Route, Routes } from 'react-router-dom'
import { describe, expect, test } from 'vitest'
import {
  bylineOf,
  matching,
  minutes,
  ShownPage,
  Videos,
} from '../../app/javascript/components/Videos'
import { fakeClient, show } from './support/screen'

const movie = {
  key: 'inc',
  kind: 'movie',
  title: 'Inception',
  year: 2010,
  count: 1,
  found: true,
  posterUrl: '/videos/inc/poster?v=1',
  feed: { id: 'f1', thumbnailUrl: null },
}

const office = {
  key: 'off',
  kind: 'episode',
  title: 'The Office',
  year: 2005,
  count: 2,
  found: true,
  posterUrl: null,
  feed: { id: 'f2', thumbnailUrl: null },
}

const episode = (id: string, number: number, title: string | null) => ({
  id,
  season: 2,
  episode: number,
  title,
  aired: '2005-10-04',
  summary: null,
  seconds: 1320,
  feed: { id: `e${id}` },
})

describe('the movies and TV page', () => {
  test('lists movies first, and TV shows on their own', async () => {
    const { client, asked } = fakeClient({
      Shows: ({ kind }) => ({ shows: kind === 'movie' ? [movie] : [office] }),
    })

    show(<Videos />, client, '/videos')

    const tile = await screen.findByRole('link', { name: /Inception/ })
    expect(tile.getAttribute('href')).toBe('/videos/inc')
    expect(within(tile).getByText('2010')).toBeTruthy()

    fireEvent.click(screen.getByRole('button', { name: 'TV shows' }))
    expect(
      await screen.findByRole('link', { name: /The Office.*2 episodes/ }),
    ).toBeTruthy()
    expect(asked.map((held) => held.variables.kind)).toEqual(
      expect.arrayContaining(['movie', 'episode']),
    )
  })

  test('says how to name a file when there is nothing yet', async () => {
    const { client } = fakeClient({ Shows: () => ({ shows: [] }) })

    show(<Videos />, client, '/videos')

    expect(await screen.findByText('No movies yet')).toBeTruthy()
    expect(screen.getByText(/Inception \(2010\)/)).toBeTruthy()
  })

  test('a show opens to its seasons and episodes, and credits where its details came from', async () => {
    const { client } = fakeClient({
      Shown: () => ({
        shown: {
          ...office,
          summary: 'An office.',
          genres: ['Comedy'],
          runtime: 30,
          directors: [],
          cast: [{ name: 'Steve Carell', as: 'Michael Scott' }],
          episodes: [episode('1', 3, 'Office Olympics'), episode('2', 4, null)],
        },
      }),
    })

    show(
      <Routes>
        <Route path="/videos/:key" element={<ShownPage />} />
      </Routes>,
      client,
      '/videos/off',
    )

    expect(
      await screen.findByRole('heading', { name: 'The Office' }),
    ).toBeTruthy()
    expect(screen.getByText('2005 · 30 min · Comedy')).toBeTruthy()
    expect(screen.getByRole('heading', { name: 'Season 2' })).toBeTruthy()
    expect(
      screen
        .getByRole('link', { name: /Office Olympics/ })
        .getAttribute('href'),
    ).toBe('/items/e1')
    expect(screen.getByRole('link', { name: /Episode 4/ })).toBeTruthy()
    expect(
      screen.getByRole('link', { name: /Play S2 E3/ }).getAttribute('href'),
    ).toBe('/items/e1')
    expect(screen.getByText('Michael Scott')).toBeTruthy()
    expect(screen.getByRole('link', { name: 'TVmaze' })).toBeTruthy()
  })

  test('formats lengths and filters by title and year', () => {
    expect(minutes(148)).toBe('2 h 28 min')
    expect(minutes(30)).toBe('30 min')
    expect(minutes(120)).toBe('2 h')
    expect(minutes(null)).toBeNull()
    expect(bylineOf(movie)).toBe('2010')
    expect(matching([movie, office], 'incep 2010')).toEqual([movie])
    expect(matching([movie, office], '')).toEqual([movie, office])
  })
})
