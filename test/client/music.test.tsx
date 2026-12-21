import type { Account } from '@masks/client'
import { act, fireEvent, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { Link, Route, Routes } from 'react-router-dom'
import { afterEach, beforeEach, describe, expect, test, vi } from 'vitest'
import { AddProvider } from '../../app/javascript/components/Add'
import { Dock } from '../../app/javascript/components/App'
import { Front, shortCount } from '../../app/javascript/components/Front'
import { FrontDoorProvider } from '../../app/javascript/components/FrontDoor'
import { Hunt } from '../../app/javascript/components/Hunt'
import {
  AlbumPage,
  ArtistPage,
  Music,
} from '../../app/javascript/components/Music'
import {
  PlayerBar,
  PlayerProvider,
} from '../../app/javascript/components/Player'
import { UploadsProvider } from '../../app/javascript/components/Uploads'
import { clock, lasting, playable } from '../../app/javascript/music'
import {
  currentOf,
  emptyQueue,
  itemsOf,
  loaded,
  nextOf,
  previousOf,
  shuffled,
} from '../../app/javascript/queue'
import { fakeClient, show } from './support/screen'

const song = (
  id: string,
  title: string,
  held: Record<string, unknown> = {},
) => ({
  id,
  title,
  artist: 'Miles Davis',
  album: 'Kind of Blue',
  albumKey: 'kob',
  number: Number(id),
  disc: 1,
  seconds: 200,
  feed: {
    id: `f${id}`,
    thumbnailUrl: null,
    references: [
      {
        id: `r${id}`,
        role: 'original',
        contentType: 'audio/flac',
        contentUrl: `/references/${id}/content`,
        goneAt: null,
      },
    ],
  },
  ...held,
})

const album = {
  key: 'kob',
  title: 'Kind of Blue',
  artist: 'Miles Davis',
  year: 1959,
  trackCount: 3,
  artUrl: '/albums/kob/cover?v=1',
  cover: null,
}
const songs = [
  song('1', 'So What'),
  song('2', 'Freddie Freeloader'),
  song('3', 'Blue in Green'),
]

describe('the queue', () => {
  test('moves through, and stops or goes round at the end', () => {
    const queue = loaded(emptyQueue<string>(), ['a', 'b', 'c'], 2)

    expect(currentOf(queue)).toBe('c')
    expect(nextOf(queue)).toBeNull()
    expect(nextOf({ ...queue, repeats: 'all' })).toBe(0)
    expect(previousOf(queue)).toBe(1)
    expect(previousOf({ ...queue, index: 0 })).toBeNull()
    expect(nextOf(emptyQueue())).toBeNull()
  })

  test('shuffling keeps the song that is on, and undoing it restores the order', () => {
    const source = Array.from({ length: 20 }, (_, place) => place)
    const queue = shuffled(loaded(emptyQueue<number>(), source, 7))

    expect(currentOf(queue)).toBe(7)
    expect([...itemsOf(queue)].sort((a, b) => a - b)).toEqual(source)

    const moved = { ...queue, index: 4 }
    const plain = shuffled(moved)
    expect(currentOf(plain)).toBe(currentOf(moved))
    expect(itemsOf(plain)).toEqual(source)
  })
})

describe('a song', () => {
  test('plays only from an audio original that is still there', () => {
    const [held] = songs
    const [file] = held.feed.references
    const only = (over: object) =>
      playable({
        ...held,
        feed: { ...held.feed, references: [{ ...file, ...over }] },
      } as never)

    expect(only({})?.url).toBe('/references/1/content')
    expect(only({ goneAt: '2026-01-01' })).toBeNull()
    expect(only({ role: 'thumbnail' })).toBeNull()
    expect(only({ contentType: 'image/png' })).toBeNull()
  })

  test('says how long it and its album play', () => {
    expect(clock(65)).toBe('1:05')
    expect(clock(3725)).toBe('1:02:05')
    expect(clock(Number.NaN)).toBe('0:00')
    expect(lasting(songs as never)).toBe('3 songs · 10 min')
  })
})

describe('the player', () => {
  let audio: HTMLMediaElement

  beforeEach(() => {
    vi.spyOn(HTMLMediaElement.prototype, 'play').mockImplementation(function (
      this: HTMLMediaElement,
    ) {
      audio = this
      Object.defineProperty(this, 'paused', {
        value: false,
        configurable: true,
      })
      this.dispatchEvent(new Event('play'))
      return Promise.resolve()
    })
    vi.spyOn(HTMLMediaElement.prototype, 'pause').mockImplementation(function (
      this: HTMLMediaElement,
    ) {
      Object.defineProperty(this, 'paused', { value: true, configurable: true })
      this.dispatchEvent(new Event('pause'))
    })
    vi.spyOn(HTMLMediaElement.prototype, 'load').mockImplementation(() => {})
  })

  afterEach(() => vi.restoreAllMocks())

  const open = (at: string, held = songs) => {
    const { client, asked } = fakeClient({
      RecordPlay: () => ({ recordPlay: { counted: true } }),
      Albums: () => ({ albums: [album] }),
      Album: () => ({ album: { ...album, tracks: held } }),
      Songs: () => ({ tracks: [held[1]] }),
      FrontCounts: () => ({
        podcasts: [],
        todoLists: [{ id: '1', openCount: 4 }],
        albums: [{ key: 'kob' }],
        movies: [],
        tv: [],
        sliceCounts: { kind: [{ key: 'image', count: 12 }] },
      }),
    })

    show(
      <PlayerProvider>
        <Routes>
          <Route path="/music" element={<Music />} />
          <Route path="/music/:key" element={<AlbumPage />} />
          <Route path="/music/artist/:name" element={<ArtistPage />} />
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
    return asked
  }

  const hear = (seconds: number) => {
    Object.defineProperty(audio, 'duration', { value: 200, configurable: true })
    for (let at = 1; at <= seconds; at += 1) {
      Object.defineProperty(audio, 'currentTime', {
        value: at,
        configurable: true,
        writable: true,
      })
      act(() => void audio.dispatchEvent(new Event('timeupdate')))
    }
  }

  test('a song heard for half its length counts as a play, and a skipped one does not', async () => {
    const asked = open('/music/kob')
    await userEvent.click(
      await screen.findByRole('button', { name: /Freddie Freeloader/ }),
    )
    hear(120)
    act(() => void audio.dispatchEvent(new Event('ended')))

    hear(10)
    await userEvent.click(screen.getByRole('button', { name: 'Previous song' }))

    const plays = asked.filter((ask) => ask.name === 'RecordPlay')
    expect(plays).toHaveLength(1)
    expect(plays[0].variables).toMatchObject({
      trackId: songs[1].id,
      seconds: 120,
      finished: true,
    })
    expect(String(plays[0].variables.key)).toMatch(/^[\w-]{8,64}$/)
  })

  test('plays an album, goes on to the next song, and stops at the end', async () => {
    open('/music/kob')
    expect(screen.queryByLabelText('Music player')).toBeNull()

    await userEvent.click(
      await screen.findByRole('button', { name: /Freddie Freeloader/ }),
    )
    expect(audio.src).toContain('/references/2/content')

    act(() => void audio.dispatchEvent(new Event('ended')))
    expect(audio.src).toContain('/references/3/content')

    act(() => void audio.dispatchEvent(new Event('ended')))
    expect(audio.src).toContain('/references/3/content')
    expect(
      screen
        .getByRole('button', { name: 'Next song' })
        .hasAttribute('disabled'),
    ).toBe(true)
  })

  test('the player is a button on the bar, in Music and everywhere else, and it links to the album and the artist', async () => {
    const { client } = fakeClient({
      Albums: () => ({ albums: [album] }),
      Album: () => ({ album: { ...album, tracks: songs } }),
      FrontCounts: () => ({
        podcasts: [],
        todoLists: [],
        albums: [{ key: 'kob' }],
        movies: [],
        tv: [],
        sliceCounts: { kind: [] },
      }),
    })

    show(
      <PlayerProvider>
        <UploadsProvider>
          <AddProvider>
            <FrontDoorProvider>
              <Link to="/todos">Leave</Link>
              <Routes>
                <Route path="/music/:key" element={<AlbumPage />} />
                <Route path="*" element={null} />
              </Routes>
              <Dock account={{ subject: '1' } as Account} who="Ana" />
            </FrontDoorProvider>
          </AddProvider>
        </UploadsProvider>
      </PlayerProvider>,
      client,
      '/music/kob',
    )

    await userEvent.click(
      await screen.findByRole('button', { name: /Freddie Freeloader/ }),
    )
    expect(screen.queryByLabelText('Music player')).toBeNull()
    expect(
      screen.getByRole('button', { name: 'Playing: Freddie Freeloader' }),
    ).toBeTruthy()

    await userEvent.click(screen.getByRole('link', { name: 'Leave' }))

    const key = screen.getByRole('button', {
      name: 'Playing: Freddie Freeloader',
    })
    await userEvent.click(key)
    const player = within(screen.getByLabelText('Music player'))
    expect(
      player
        .getByRole('link', { name: 'Freddie Freeloader' })
        .getAttribute('href'),
    ).toBe('/music/kob')
    expect(
      player.getByRole('link', { name: 'Miles Davis' }).getAttribute('href'),
    ).toBe('/music/artist/Miles%20Davis')
    await userEvent.click(key)
    expect(screen.queryByLabelText('Music player')).toBeNull()
  })

  test('an artist has songs, albums, and one key that plays them all', async () => {
    open('/music')
    await userEvent.click(
      await screen.findByRole('button', { name: 'Artists' }),
    )
    await userEvent.click(
      screen.getByRole('link', { name: /Miles Davis\s*1 album/ }),
    )

    expect(
      await screen.findByRole('heading', { name: 'Miles Davis' }),
    ).toBeTruthy()
    expect(screen.getByRole('link', { name: /Kind of Blue/ })).toBeTruthy()

    await userEvent.click(screen.getByRole('button', { name: 'Play' }))
    await waitFor(() => expect(audio.src).toContain('/references/1/content'))
  })

  test('says so when the browser cannot play a file, and closes cleanly', async () => {
    open('/music/kob')
    await userEvent.click(
      await screen.findByRole('button', { name: /So What/ }),
    )

    fireEvent(audio, new Event('error'))
    expect(screen.getByRole('alert').textContent).toBe(
      'This song cannot be played here.',
    )

    await userEvent.click(
      screen.getByRole('button', { name: 'Close the player' }),
    )
    expect(screen.queryByLabelText('Music player')).toBeNull()
  })

  test('a song whose file is gone cannot be picked', async () => {
    open('/music/kob', [
      song('1', 'So What', {
        feed: { id: 'f1', thumbnailUrl: null, references: [] },
      }),
      songs[1],
    ])

    expect(
      (await screen.findByRole('button', { name: /So What/ })).hasAttribute(
        'disabled',
      ),
    ).toBe(true)
  })

  test('finds a song, and plays it inside its album', async () => {
    open('/music')
    expect(
      await screen.findByRole('link', { name: /Kind of Blue/ }),
    ).toBeTruthy()

    await userEvent.type(
      screen.getByRole('textbox', { name: 'Find a song or an album' }),
      'freddie',
    )
    await userEvent.click(
      await screen.findByRole('button', { name: /Freddie Freeloader/ }),
    )

    await waitFor(() => expect(audio.src).toContain('/references/2/content'))
    expect(
      screen
        .getByRole('button', { name: 'Next song' })
        .hasAttribute('disabled'),
    ).toBe(false)
  })
})

describe('the logo menu', () => {
  test('shortens a large count the way the phone does', () => {
    expect([7, 999, 1000, 8390, 12_400, 999_600].map(shortCount)).toEqual([
      '7',
      '999',
      '1k',
      '8.4k',
      '12k',
      '1M',
    ])
  })

  test('opens every place before its count, and keeps one that is empty', async () => {
    const { client } = fakeClient({
      FrontCounts: () => ({
        podcasts: [],
        todoLists: [
          { id: '1', openCount: 4 },
          { id: '2', openCount: 3 },
        ],
        albums: [],
        movies: [],
        tv: [],
        sliceCounts: { kind: [{ key: 'image', count: 12 }] },
      }),
    })

    show(
      <FrontDoorProvider>
        <Front account={{ subject: '1' } as Account} who="Ana" />
      </FrontDoorProvider>,
      client,
    )
    expect(screen.queryByRole('navigation', { name: 'Go to' })).toBeNull()
    fireEvent.click(screen.getByRole('button', { name: 'Go to' }))

    expect(screen.getAllByRole('link')).toHaveLength(9)
    expect(
      screen.getByRole('link', { name: 'Ana, account' }).getAttribute('href'),
    ).toBe('/settings/account')
    expect(
      screen.getByRole('link', { name: 'Resources' }).getAttribute('href'),
    ).toBe('/settings/resources')
    expect(
      screen.getByRole('link', { name: 'Settings' }).getAttribute('href'),
    ).toBe('/settings/preferences')
    expect(
      screen.getByRole('link', { name: 'Everything' }).getAttribute('href'),
    ).toBe('/')
    const photos = await screen.findByRole('link', { name: '12 Photos' })
    expect(photos.getAttribute('href')).toBe('/?kind=image')
    expect(
      screen.getByRole('link', { name: '7 To do' }).getAttribute('href'),
    ).toBe('/todos')
    expect(screen.getByRole('link', { name: '0 Music' })).toBeTruthy()
  })

  test('marks the place it is in, and closes once a place is chosen', async () => {
    const { client } = fakeClient({
      FrontCounts: () => ({
        podcasts: [],
        todoLists: [],
        albums: [{ key: 'kob' }],
        movies: [],
        tv: [],
        sliceCounts: { kind: [{ key: 'image', count: 12 }] },
      }),
    })

    show(
      <FrontDoorProvider>
        <Front account={{ subject: '1' } as Account} who="Ana" />
      </FrontDoorProvider>,
      client,
      '/music/kob',
    )
    fireEvent.click(screen.getByRole('button', { name: 'Go to' }))
    const music = await screen.findByRole('link', { name: '1 Music' })
    expect(music.getAttribute('aria-current')).toBe('page')
    expect(music.getAttribute('href')).toBe('/music')

    fireEvent.click(screen.getByRole('link', { name: '12 Photos' }))
    await waitFor(() =>
      expect(screen.queryByRole('navigation', { name: 'Go to' })).toBeNull(),
    )
  })

  test('puts the places nearest the thumb on a phone', async () => {
    const wide = window.matchMedia
    window.matchMedia = ((query: string) => ({
      matches: query === '(max-width: 640px)',
      media: query,
      addEventListener: () => {},
      removeEventListener: () => {},
      addListener: () => {},
      removeListener: () => {},
    })) as unknown as typeof window.matchMedia

    try {
      const { client } = fakeClient({
        FrontCounts: () => ({
          todoLists: [],
          podcasts: [],
          albums: [],
          movies: [],
          tv: [],
          sliceCounts: { kind: [] },
        }),
      })
      show(
        <FrontDoorProvider>
          <Front account={{ subject: '1' } as Account} who="Ana" />
        </FrontDoorProvider>,
        client,
      )
      fireEvent.click(screen.getByRole('button', { name: 'Go to' }))

      const order = screen
        .getAllByRole('link')
        .map((link) => link.getAttribute('href'))
      expect(order).toEqual([
        '/settings/account',
        '/settings/preferences',
        '/settings/resources',
        '/ask',
        '/',
        '/todos',
        '/music',
        '/podcasts',
        '/?kind=image',
      ])
    } finally {
      window.matchMedia = wide
    }
  })
})
