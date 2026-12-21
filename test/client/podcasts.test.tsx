import { act, fireEvent, screen, waitFor } from '@testing-library/react'
import { Route, Routes } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, test, vi } from 'vitest'
import { createXixo, KeepPlaceDocument, UpNextDocument } from 'xixo'
import { AddProvider } from '../../app/javascript/components/Add'
import { EpisodePage } from '../../app/javascript/components/EpisodePage'
import { Hunt } from '../../app/javascript/components/Hunt'
import {
  PlayerBar,
  PlayerProvider,
} from '../../app/javascript/components/Player'
import {
  homeCountry,
  PodcastPage,
  Podcasts,
} from '../../app/javascript/components/Podcasts'
import { UploadsProvider } from '../../app/javascript/components/Uploads'
import {
  isLink,
  keptAt,
  listened,
  nextSpeed,
  placeOf,
  spoken,
} from '../../app/javascript/podcasts'
import {
  chapterAt,
  jumpAt,
  jumpsIn,
  timedFor,
  toldThisWeek,
} from '../../app/javascript/skips'
import { fakeClient, show } from './support/screen'

const card = {
  __typename: 'Podcast' as const,
  id: '7',
  title: 'Tea Time',
  author: 'Ana Leaf',
  artUrl: null,
  following: true,
  latestAt: '2026-12-01T00:00:00Z',
  episodeCount: 2,
}

const episode = (id: string, more: object = {}) => ({
  __typename: 'Episode' as const,
  id,
  podcastId: '7',
  title: `Episode ${id}`,
  description: 'Notes',
  publishedAt: '2026-12-01T00:00:00Z',
  seconds: 3600,
  state: 'saved',
  error: null,
  feedId: '1',
  playUrl: `/references/${id}/content`,
  place: 0,
  finished: false,
  audio: { id, contentUrl: `/references/${id}/content` },
  ...more,
})

const listed = (id: string, more: object = {}) =>
  episode(id, {
    state: 'listed',
    audio: null,
    feedId: null,
    playUrl: `/episodes/${id}/audio`,
    ...more,
  })

const times = {
  chapters: [
    { at: 0, title: 'Leaves' },
    { at: 300, title: 'Water' },
  ],
  ads: [{ from: 100, to: 160 }],
  silences: [
    { from: 10, to: 12 },
    { from: 110, to: 115 },
  ],
}

const coming = (id: string, more: object = {}) =>
  episode(id, {
    gist: 'Steep it less.',
    podcast: card,
    publishedAt: new Date().toISOString(),
    ...more,
  })

describe('podcasts', () => {
  let audio: HTMLAudioElement

  beforeEach(() => {
    window.localStorage.clear()
    audio = document.createElement('audio')
    let paused = true
    Object.defineProperty(audio, 'paused', { get: () => paused })
    audio.play = vi.fn(async () => {
      paused = false
      audio.dispatchEvent(new Event('play'))
    })
    audio.pause = vi.fn(() => {
      if (paused) return
      paused = true
      audio.dispatchEvent(new Event('pause'))
    })
    audio.load = vi.fn()
    vi.stubGlobal(
      'Audio',
      vi.fn(function Audio() {
        return audio
      }),
    )
  })

  afterEach(() => {
    vi.unstubAllGlobals()
    vi.restoreAllMocks()
  })

  const open = (at: string, episodes = [episode('1')], following = true) => {
    const { client, asked } = fakeClient({
      Podcasts: () => ({ podcasts: [card] }),
      FoundPodcasts: () => ({
        foundPodcasts: [
          {
            title: 'Tea Time',
            author: 'Ana Leaf',
            address: 'https://tea.example/feed',
            artUrl: null,
            podcastId: '7',
          },
          {
            title: 'Tea Talk',
            author: null,
            address: 'https://talk.example/feed',
            artUrl: null,
            podcastId: null,
          },
        ],
      }),
      TopPodcasts: ({ category }) => ({
        topPodcasts: [
          {
            title: category ? 'Byte Talk' : 'Top Tea',
            author: 'Lu Park',
            address: category
              ? 'https://byte.example/feed'
              : 'https://top.example/feed',
            artUrl: null,
            podcastId: null,
          },
        ],
        podcastCategories: [{ id: '1318', name: 'Technology' }],
        podcastCountries: ['de', 'us'],
      }),
      Podcast: () => ({
        podcast: {
          ...card,
          following,
          description: 'About tea',
          website: null,
          error: null,
          checkedAt: null,
          episodes,
        },
      }),
      UpNext: () => ({ upNext: [coming('1'), coming('5')] }),
      EpisodeTimes: () => ({ episode: { id: '1', ...times } }),
      EpisodePage: () => ({
        episode: {
          ...coming('1'),
          chapters: times.chapters,
          moments: [
            { id: '11', at: 4, words: 'Green tea goes bitter.' },
            { id: '12', at: 320, words: 'Boil it less.' },
          ],
        },
      }),
      SaidInEpisodes: () => ({
        saidInEpisodes: [
          { id: '12', at: 320, words: 'Boil it less.', episode: coming('1') },
        ],
      }),
      PlayNext: () => ({ playNext: { episode: { id: '1' } } }),
      ImportPodcasts: () => ({ importPodcasts: { count: 2 } }),
      KeepPlace: () => ({
        keepPlace: {
          episode: {
            __typename: 'Episode',
            id: '1',
            place: 0,
            finished: false,
          },
        },
      }),
      SaveEpisode: () => ({
        saveEpisode: {
          episode: { __typename: 'Episode', id: '2', state: 'saving' },
        },
      }),
      OpenPodcast: () => ({ openPodcast: { podcast: card } }),
      FollowPodcast: () => ({ followPodcast: { podcast: card } }),
    })
    show(
      <PlayerProvider>
        <Routes>
          <Route path="/podcasts" element={<Podcasts />} />
          <Route path="/podcasts/:id" element={<PodcastPage />} />
          <Route path="/podcasts/:id/:episode" element={<EpisodePage />} />
        </Routes>
        <PlayerBar />
        <UploadsProvider>
          <AddProvider>
            <Hunt />
          </AddProvider>
        </UploadsProvider>
      </PlayerProvider>,
      client,
      at,
    )
    const kept = () =>
      asked
        .filter((ask) => ask.name === 'KeepPlace')
        .map(({ variables }) => variables)

    return { asked, kept }
  }

  test('following a link keeps the page and says Following', async () => {
    const { asked } = open('/podcasts')
    fireEvent.change(
      screen.getByRole('textbox', { name: 'Find a show, or paste its link' }),
      {
        target: { value: ' https://tea.example/feed ' },
      },
    )
    fireEvent.click(await screen.findByRole('button', { name: 'Follow' }))

    expect(
      await screen.findByRole('button', { name: 'Following' }),
    ).toBeTruthy()
    expect(screen.queryByRole('heading', { name: 'Tea Time' })).toBeNull()
    expect(
      asked.find((ask) => ask.name === 'FollowPodcast')?.variables.address,
    ).toBe('https://tea.example/feed')
  })

  test('a show is found by its name and followed', async () => {
    const { asked } = open('/podcasts')
    fireEvent.change(
      screen.getByRole('textbox', { name: 'Find a show, or paste its link' }),
      { target: { value: 'tea t' } },
    )
    expect(screen.queryByRole('button', { name: 'Follow' })).toBeNull()

    const follow = await screen.findByRole('button', {
      name: 'Follow Tea Talk',
    })
    expect(screen.queryByRole('button', { name: 'Open Tea Time' })).toBeNull()
    expect(screen.getAllByText('Tea Time')).toHaveLength(1)
    expect(
      asked
        .filter((ask) => ask.name === 'FoundPodcasts')
        .map(({ variables }) => variables.term),
    ).toEqual(['tea t'])

    fireEvent.click(follow)
    expect(
      await screen.findByRole('button', { name: 'Following' }),
    ).toBeTruthy()
    expect(screen.queryByRole('heading', { level: 1 })).toBeNull()
    fireEvent.click(screen.getByRole('button', { name: 'Open Tea Talk' }))
    await screen.findByRole('heading', { name: 'Tea Time', level: 1 })
    expect(
      asked.find((ask) => ask.name === 'FollowPodcast')?.variables.address,
    ).toBe('https://talk.example/feed')
  })

  test('top shows are listed before anything is typed, by category and country', async () => {
    localStorage.removeItem('xixo.podcast-country')
    const { asked } = open('/podcasts')
    expect(
      await screen.findByRole('button', { name: 'Follow Top Tea' }),
    ).toBeTruthy()

    fireEvent.click(screen.getByRole('button', { name: 'Technology' }))
    fireEvent.click(
      await screen.findByRole('button', { name: 'Follow Byte Talk' }),
    )
    expect(
      await screen.findByRole('button', { name: 'Following' }),
    ).toBeTruthy()

    const tops = asked.filter((ask) => ask.name === 'TopPodcasts')
    expect(tops.map(({ variables }) => variables.category ?? null)).toEqual([
      null,
      '1318',
    ])
    expect(tops[0].variables.country).toBe(homeCountry(navigator.languages))
    expect(
      asked.find((ask) => ask.name === 'FollowPodcast')?.variables.address,
    ).toBe('https://byte.example/feed')
  })

  test('the home country comes from the first language, or its usual region', () => {
    expect(homeCountry(['de-AT', 'fr-FR'])).toBe('at')
    expect(homeCountry(['fr'])).toBe('fr')
    expect(homeCountry([])).toBe('us')
  })

  test('a show that was stopped is followed again by its id', async () => {
    const { asked } = open('/podcasts/7', [episode('1')], false)
    fireEvent.click(await screen.findByRole('button', { name: 'Follow' }))

    await waitFor(() =>
      expect(
        asked.find((ask) => ask.name === 'FollowPodcast')?.variables.id,
      ).toBe('7'),
    )
  })

  test('an episode starts where it was left, keeps its place, and ends without repeating', async () => {
    const { kept } = open('/podcasts/7', [episode('1', { place: 600 })])
    expect(await screen.findByText(/50 min left/)).toBeTruthy()

    fireEvent.click(screen.getByRole('button', { name: 'Play Episode 1' }))
    expect(audio.src).toContain('/references/1/content')
    expect(kept()).toEqual([])

    act(() => void audio.dispatchEvent(new Event('loadedmetadata')))
    expect(audio.currentTime).toBe(600)

    fireEvent.click(screen.getByRole('button', { name: 'Forward 30 seconds' }))
    expect(audio.currentTime).toBe(630)
    act(() => void audio.dispatchEvent(new Event('timeupdate')))
    expect(kept()).toEqual([{ episodeId: '1', seconds: 630, finished: false }])

    audio.currentTime = 640
    fireEvent.click(screen.getByRole('button', { name: 'Pause' }))
    expect(kept().at(-1)).toEqual({
      episodeId: '1',
      seconds: 640,
      finished: false,
    })

    act(() => void audio.dispatchEvent(new Event('ended')))
    expect(kept().at(-1)).toEqual({
      episodeId: '1',
      seconds: 0,
      finished: true,
    })

    Object.defineProperty(audio, 'ended', { value: true })
    audio.currentTime = 3600
    fireEvent.click(screen.getByRole('button', { name: 'Close the player' }))
    expect(kept().at(-1)?.finished).toBe(true)
    expect(screen.queryByRole('button', { name: 'Next song' })).toBeNull()
  })

  test('the list asks again once a new place is kept', async () => {
    const { asked } = open('/podcasts/7')
    fireEvent.click(
      await screen.findByRole('button', { name: 'Play Episode 1' }),
    )
    act(() => void audio.dispatchEvent(new Event('loadedmetadata')))
    const before = asked.filter((ask) => ask.name === 'Podcast').length
    audio.currentTime = 90
    fireEvent.click(screen.getByRole('button', { name: 'Pause' }))

    await waitFor(() =>
      expect(
        asked.filter((ask) => ask.name === 'Podcast').length,
      ).toBeGreaterThan(before),
    )
  })

  test('a show without a cover asks a few more times, then stops', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true })
    try {
      const { asked } = open('/podcasts/7')
      await screen.findByRole('heading', { name: 'Tea Time' })
      const count = () => asked.filter((ask) => ask.name === 'Podcast').length
      const before = count()
      await act(() => vi.advanceTimersByTimeAsync(60_000))

      expect(count() - before).toBe(5)
    } finally {
      vi.useRealTimers()
    }
  })

  test('the speed is kept for the next episode', async () => {
    open('/podcasts/7')
    fireEvent.click(
      await screen.findByRole('button', { name: 'Play Episode 1' }),
    )
    fireEvent.click(screen.getByRole('button', { name: 'Speed, 1 times' }))

    expect(audio.playbackRate).toBe(1.25)
    expect(window.localStorage.getItem('xixo.speed')).toBe('1.25')
  })

  test('a show opens without being followed', async () => {
    const { asked } = open('/podcasts')
    fireEvent.change(
      screen.getByRole('textbox', { name: 'Find a show, or paste its link' }),
      { target: { value: 'tea t' } },
    )
    fireEvent.click(
      await screen.findByRole('button', { name: 'Open Tea Talk' }),
    )
    await screen.findByRole('heading', { name: 'Tea Time', level: 1 })

    expect(
      asked.find((ask) => ask.name === 'OpenPodcast')?.variables.address,
    ).toBe('https://talk.example/feed')
    expect(asked.some((ask) => ask.name === 'FollowPodcast')).toBe(false)
  })

  test('an episode streams before it is saved, and opens to its notes', async () => {
    open('/podcasts/7', [listed('2')])
    fireEvent.click(
      await screen.findByRole('button', { name: 'Play Episode 2' }),
    )
    expect(audio.src).toContain('/episodes/2/audio')

    expect(
      screen
        .getAllByRole('link', { name: /^Episode 2/ })[0]
        .getAttribute('href'),
    ).toBe('/podcasts/7/2')
  })

  const playing = async () => {
    fireEvent.click(
      await screen.findByRole('button', { name: 'Play Episode 1' }),
    )
    act(() => void audio.dispatchEvent(new Event('loadedmetadata')))
    fireEvent.click(
      screen.getByRole('button', { name: 'Chapters and sleep timer' }),
    )
    await screen.findByRole('button', { name: /Water/ })
  }

  test('an ad is skipped once, and can be played', async () => {
    open('/podcasts/7')
    await playing()
    audio.currentTime = 100.1
    act(() => void audio.dispatchEvent(new Event('timeupdate')))
    expect(audio.currentTime).toBe(160)

    fireEvent.click(
      screen.getByRole('button', { name: 'Skipped an ad. Play it' }),
    )
    act(() => void audio.dispatchEvent(new Event('timeupdate')))
    expect(audio.currentTime).toBe(100)
  })

  test('ads play when skipping is off, and that choice is kept', async () => {
    open('/podcasts/7')
    await playing()
    fireEvent.click(screen.getByRole('switch', { name: 'Skip ads' }))
    audio.currentTime = 100.1
    act(() => void audio.dispatchEvent(new Event('timeupdate')))

    expect(audio.currentTime).toBe(100.1)
    expect(window.localStorage.getItem('xixo.skips')).toBe(
      '{"ads":false,"silences":false}',
    )
  })

  test('the next episode plays when one ends, unless it is the last for tonight', async () => {
    open('/podcasts/7')
    await playing()
    act(() => void audio.dispatchEvent(new Event('pause')))
    Object.defineProperty(audio, 'ended', { value: true, configurable: true })
    act(() => void audio.dispatchEvent(new Event('ended')))
    await waitFor(() => expect(audio.src).toContain('/references/5/content'))

    fireEvent.click(screen.getByRole('button', { name: 'End of episode' }))
    act(() => void audio.dispatchEvent(new Event('loadedmetadata')))
    act(() => void audio.dispatchEvent(new Event('ended')))
    await act(async () => {})
    expect(audio.src).toContain('/references/5/content')
  })

  test('the sleep timer pauses the episode', async () => {
    open('/podcasts/7')
    await playing()
    vi.useFakeTimers()
    try {
      fireEvent.click(screen.getByRole('button', { name: '15 min' }))
      act(() => void vi.advanceTimersByTime(14 * 60_000))
      expect(audio.paused).toBe(false)
      act(() => void vi.advanceTimersByTime(60_000))
      expect(audio.paused).toBe(true)
    } finally {
      vi.useRealTimers()
    }
  })

  test('an episode page plays from a moment in its transcript', async () => {
    const { asked } = open('/podcasts/7/1')
    expect(await screen.findByText('Steep it less.')).toBeTruthy()
    fireEvent.change(
      screen.getByRole('textbox', { name: 'Find in this episode' }),
      { target: { value: 'boil' } },
    )
    expect(screen.queryByText('Green tea goes bitter.')).toBeNull()
    fireEvent.click(screen.getByRole('button', { name: /Boil it less/ }))
    act(() => void audio.dispatchEvent(new Event('loadedmetadata')))
    expect(audio.currentTime).toBe(320)

    fireEvent.click(screen.getByRole('button', { name: 'Play next' }))
    await waitFor(() =>
      expect(asked.find((ask) => ask.name === 'PlayNext')?.variables.id).toBe(
        '1',
      ),
    )
  })

  test('the Podcasts page has what is next, the week in short, and what was said', async () => {
    open('/podcasts')
    expect(await screen.findByRole('heading', { name: 'Up next' })).toBeTruthy()
    fireEvent.click(screen.getByRole('button', { name: 'Catch me up' }))
    expect(screen.getAllByText('Steep it less.')).toHaveLength(2)

    fireEvent.change(
      screen.getByRole('textbox', { name: 'Find a show, or paste its link' }),
      { target: { value: 'boil' } },
    )
    fireEvent.click(await screen.findByRole('button', { name: /Boil it less/ }))
    act(() => void audio.dispatchEvent(new Event('loadedmetadata')))
    expect(audio.currentTime).toBe(320)
  })

  test('shows from another app are imported', async () => {
    const { asked } = open('/podcasts')
    fireEvent.change(await screen.findByLabelText('File of shows'), {
      target: { files: [new File(['<opml/>'], 'shows.opml')] },
    })

    expect(
      await screen.findByText('xixo now follows 2 more shows.'),
    ).toBeTruthy()
    expect(
      asked.find((ask) => ask.name === 'ImportPodcasts')?.variables.opml,
    ).toBe('<opml/>')
  })

  test('an episode that is not saved can be saved, and a failed one says why', async () => {
    const { asked } = open('/podcasts/7', [
      listed('2'),
      listed('3', { state: 'failed', error: 'The address did not answer.' }),
    ])
    fireEvent.click(
      await screen.findByRole('button', { name: 'Save Episode 2' }),
    )

    await waitFor(() =>
      expect(
        asked.find((ask) => ask.name === 'SaveEpisode')?.variables.id,
      ).toBe('2'),
    )
    expect(screen.getByText(/The address did not answer/)).toBeTruthy()
    expect(
      screen.getByRole('button', { name: 'Try again to save Episode 3' }),
    ).toBeTruthy()
  })
})

test('a place from another device wins over the one kept here', () => {
  const held = { id: '1', podcastId: '7', place: 0, finished: false }
  const kept = keptAt(held, 600, false)

  expect(placeOf(held, kept)).toBe(600)
  expect(placeOf({ ...held, place: 600 }, kept)).toBe(600)
  expect(placeOf({ ...held, place: 3000 }, kept)).toBe(3000)
  expect(placeOf({ ...held, finished: true }, kept)).toBe(0)
})

test('only the audio that xixo heard is skipped through', () => {
  const jumps = jumpsIn(times, { ads: true, silences: true })
  expect(jumps.map((jump) => jump.from)).toEqual([10, 100])
  expect(jumpAt(jumps, 130, new Set())).toBeUndefined()
  expect(jumpAt(jumps, 100, new Set([100]))).toBeUndefined()

  const streamed = timedFor(times, '/episodes/1/audio')
  expect(jumpsIn(streamed, { ads: true, silences: true })).toEqual([])
  expect(chapterAt(streamed.chapters, 299.6)?.title).toBe('Water')
})

test('Catch me up has this week only', () => {
  const now = Date.parse('2026-12-20T00:00:00Z')
  const held = [
    { gist: 'New', publishedAt: '2026-12-19T00:00:00Z' },
    { gist: 'Old', publishedAt: '2026-12-01T00:00:00Z' },
    { gist: null, publishedAt: '2026-12-19T00:00:00Z' },
  ]
  expect(toldThisWeek(held, now).map((one) => one.gist)).toEqual(['New'])
})

test('a link is told apart from a name', () => {
  for (const link of [
    'https://tea.example/feed',
    'tea.example/feed',
    'feed://tea.example',
    'podcasts.apple.com/us/podcast/id1',
  ])
    expect(isLink(link)).toBe(true)
  for (const name of ['tea', 'tea time', 'Dr. Tea', '99% tea'])
    expect(isLink(name)).toBe(false)
})

test('lengths and speeds read plainly', () => {
  expect(spoken(20)).toBe('1 min')
  expect(spoken(3600)).toBe('1 hr')
  expect(spoken(3900)).toBe('1 hr 5 min')
  expect(nextSpeed(1)).toBe(1.25)
  expect(nextSpeed(2)).toBe(1)
  expect(listened(episode('1', { finished: true }))).toBe('Finished')
  expect(listened(episode('1', { seconds: null, place: 120 }))).toBe('2 min in')
})

test('a kept place is sent so that it outlives the page', async () => {
  const fetched = vi.fn(
    async (_url: string, _options: RequestInit) =>
      new Response('{"data":{"keepPlace":null}}', {
        headers: { 'Content-Type': 'application/json' },
      }),
  )
  vi.stubGlobal('fetch', fetched)
  const client = createXixo({ url: '/graphql', csrfToken: () => 'held' })
  const place = { episodeId: '1', seconds: 90, finished: false }

  try {
    await client
      .mutation(KeepPlaceDocument, place, { outlivesPage: true })
      .toPromise()
    await client.mutation(KeepPlaceDocument, place).toPromise()
  } finally {
    vi.unstubAllGlobals()
  }

  const [lasting, plain] = fetched.mock.calls.map(([, options]) => options)
  expect(lasting.keepalive).toBe(true)
  expect(lasting.method).toBe('POST')
  expect(new Headers(lasting.headers).get('X-CSRF-Token')).toBe('held')
  expect(plain.keepalive).toBeUndefined()
})

test('a query is posted, because the server answers nothing else', async () => {
  const fetched = vi.fn(
    async (_url: string, _options: RequestInit) =>
      new Response('{"data":{"upNext":[]}}', {
        headers: { 'Content-Type': 'application/json' },
      }),
  )
  vi.stubGlobal('fetch', fetched)

  try {
    await createXixo({ url: '/graphql' }).query(UpNextDocument, {}).toPromise()
  } finally {
    vi.unstubAllGlobals()
  }

  const [url, options] = fetched.mock.calls[0]
  expect(url).toBe('/graphql')
  expect(options.method).toBe('POST')
})
