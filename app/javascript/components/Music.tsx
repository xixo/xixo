import { ActionIcon, Loader, Menu, Stack, Text } from '@mantine/core'
import { useDebouncedValue } from '@mantine/hooks'
import {
  IconArrowsShuffle,
  IconArrowsSort,
  IconDots,
  IconMicrophone2,
  IconMusic,
  IconPlayerPauseFilled,
  IconPlayerPlayFilled,
  IconSearch,
  IconVolume,
} from '@tabler/icons-react'
import { type ReactNode, useMemo, useRef, useState } from 'react'
import { Link, useParams, useSearchParams } from 'react-router-dom'
import {
  type AlbumCardFragment,
  AlbumDocument,
  AlbumsDocument,
  type SongFragment,
  SongsDocument,
} from 'xixo'
import { useQuery, useXixo } from 'xixo/react'
import { useTitle } from '../hooks/useTitle'
import {
  type Artist,
  albumLetter,
  albumsBy,
  artistPath,
  artistsIn,
  folded,
  initialsOf,
  lately,
  letterOf,
  ORDERS,
  type Order,
  once,
  type Shelf,
  seedOf,
  shelved,
  songsBy,
  sorted,
} from '../library'
import {
  artOf,
  bylineOf,
  clock,
  lasting,
  matching,
  type Playable,
  playable,
} from '../music'
import { Failed } from './Failed'
import { Nothing } from './Grouped'
import { Played } from './Played'
import { Art, usePlayer } from './Player'

const ORDER = 'xixo.music.order'
const LONG = 24
const FEW = 5

function keptOrder(): Order {
  const held = window.localStorage.getItem(ORDER) ?? ''
  return held in ORDERS ? (held as Order) : 'artist'
}

export function Music() {
  useTitle('Music')
  const [params, setParams] = useSearchParams()
  const asked = (params.get('q') ?? '').trim()
  const [filter, setFilter] = useState('')
  const typed = asked || filter
  const [term] = useDebouncedValue(asked, 250)
  const [order, setOrder] = useState(keptOrder)
  const held = useQuery(AlbumsDocument)
  const found = useQuery(SongsDocument, { query: term }, { skip: !term })

  const albums = held.data?.albums ?? []
  const searching = typed.trim() !== ''
  const by = params.get('by')
  const byArtist = by === 'artist'
  const played = by === 'played'
  const artists = useMemo(() => artistsIn(albums), [albums])
  const shelves = useMemo(
    () => shelved(sorted(albums, order), albumLetter(order)),
    [albums, order],
  )
  const artistShelves = useMemo(
    () => shelved(artists, (artist) => letterOf(artist.name)),
    [artists],
  )

  const shown = matching(albums, typed)
  const songs = term && asked ? once(found.data?.tracks ?? []) : []
  const people = searching
    ? artists
        .filter((artist) =>
          folded(typed)
            .split(/\s+/)
            .every((word) => artist.id.includes(word)),
        )
        .slice(0, FEW)
    : []

  const show = (chosen: 'album' | 'artist' | 'played') =>
    setParams(
      (now) => {
        if (chosen !== 'album') now.set('by', chosen)
        else now.delete('by')
        return now
      },
      { replace: true },
    )

  return (
    <Stack gap="var(--s5)">
      {held.error && <Failed error={held.error} retry={held.refetch} />}
      {found.error && <Failed error={found.error} retry={found.refetch} />}
      {!held.data && held.loading && <Loader size="sm" color="var(--accent)" />}

      {!asked && albums.length > 0 && (
        <label className="music-find">
          <IconSearch size={18} aria-hidden />
          <input
            type="search"
            value={filter}
            placeholder="Find an artist or album"
            aria-label="Find an artist or album"
            autoComplete="off"
            spellCheck={false}
            onChange={(event) => setFilter(event.target.value)}
          />
        </label>
      )}

      {!searching && albums.length > 0 && (
        <>
          {!byArtist && !played && (
            <>
              <Lately
                title="Recently played"
                albums={lately(albums, 'playedAt')}
              />
              <Lately
                title="Recently added"
                albums={lately(albums, 'addedAt')}
              />
            </>
          )}

          <div className="music-sort">
            <button
              type="button"
              className="chip"
              aria-pressed={!byArtist && !played}
              data-on={!byArtist && !played}
              onClick={() => show('album')}
            >
              Albums
            </button>
            <button
              type="button"
              className="chip"
              aria-pressed={byArtist}
              data-on={byArtist}
              onClick={() => show('artist')}
            >
              Artists
            </button>
            <button
              type="button"
              className="chip"
              aria-pressed={played}
              data-on={played}
              onClick={() => show('played')}
            >
              Played
            </button>
            {!byArtist && !played && (
              <label className="music-order">
                <IconArrowsSort size={18} aria-hidden />
                <select
                  aria-label="Sort by"
                  value={order}
                  onChange={(event) => {
                    const chosen = event.target.value as Order
                    window.localStorage.setItem(ORDER, chosen)
                    setOrder(chosen)
                  }}
                >
                  {Object.entries(ORDERS).map(([key, name]) => (
                    <option key={key} value={key}>
                      {name}
                    </option>
                  ))}
                </select>
              </label>
            )}
          </div>

          {played ? (
            <Played />
          ) : byArtist ? (
            <Shelves
              shelves={artistShelves}
              className="artists"
              draw={(artist) => <ArtistRow key={artist.id} artist={artist} />}
            />
          ) : (
            <Shelves
              shelves={shelves}
              className="albums"
              draw={(album) => <AlbumTile key={album.key} album={album} />}
            />
          )}
        </>
      )}

      {people.length > 0 && (
        <section>
          <h2 className="music-heading">Artists</h2>
          <div className="artists">
            {people.map((artist) => (
              <ArtistRow key={artist.id} artist={artist} />
            ))}
          </div>
        </section>
      )}

      {songs.length > 0 && (
        <section>
          <h2 className="music-heading">Songs</h2>
          <Found songs={songs} albums={albums} />
        </section>
      )}

      {searching && shown.length > 0 && (
        <section>
          <h2 className="music-heading">Albums</h2>
          <div className="albums">
            {shown.map((album) => (
              <AlbumTile key={album.key} album={album} />
            ))}
          </div>
        </section>
      )}

      {held.data &&
        shown.length === 0 &&
        songs.length === 0 &&
        people.length === 0 &&
        !found.loading && (
          <Nothing
            icon={IconMusic}
            title={searching ? 'No song or album matches that' : 'No music yet'}
          >
            {searching
              ? null
              : 'Songs with an album or artist tag show up here.'}
          </Nothing>
        )}
    </Stack>
  )
}

function Shelves<Item>({
  shelves,
  className,
  draw,
}: {
  shelves: Shelf<Item>[]
  className: string
  draw: (item: Item) => ReactNode
}) {
  const starts = useRef(new Map<string, HTMLElement>())
  const count = shelves.reduce((sum, shelf) => sum + shelf.items.length, 0)
  const railed = shelves.length > 3 && count >= LONG

  const jump = (letter: string) =>
    starts.current.get(letter)?.scrollIntoView({ block: 'start' })

  return (
    <div className="shelves" data-railed={railed}>
      <div className={className}>
        {shelves.map((shelf) =>
          shelf.items.map((item, place) =>
            place === 0 ? (
              <div
                key={shelf.letter}
                className="shelf-start"
                ref={(element) => {
                  if (element) starts.current.set(shelf.letter, element)
                  else starts.current.delete(shelf.letter)
                }}
              >
                {draw(item)}
              </div>
            ) : (
              draw(item)
            ),
          ),
        )}
      </div>
      {railed && (
        <nav
          className="rail"
          aria-label="Jump to"
          onPointerMove={(event) => {
            if (event.buttons !== 1) return
            const under = document.elementFromPoint(
              event.clientX,
              event.clientY,
            )
            const letter = under?.closest<HTMLElement>('[data-letter]')
            if (letter?.dataset.letter) jump(letter.dataset.letter)
          }}
        >
          {shelves.map(({ letter }) => (
            <button
              key={letter}
              type="button"
              data-letter={letter}
              aria-label={letter}
              onPointerDown={(event) =>
                event.currentTarget.releasePointerCapture?.(event.pointerId)
              }
              onClick={() => jump(letter)}
            >
              {letter.length === 4 ? `’${letter.slice(2)}` : letter}
            </button>
          ))}
        </nav>
      )}
    </div>
  )
}

function AlbumTile({ album, by }: { album: AlbumCardFragment; by?: string }) {
  const [first, second] = album.artUrl
    ? [album.title, by ?? bylineOf(album)]
    : by
      ? [by, '\u00a0']
      : [
          album.artist ?? album.title,
          album.year ? String(album.year) : '\u00a0',
        ]

  return (
    <Link
      to={`/music/${album.key}`}
      className="album"
      aria-label={`${album.title}, ${by ?? bylineOf(album)}`}
    >
      <Art url={album.artUrl ?? null} drawn={drawnOf(album)} />
      <span className="album-title">{first}</span>
      <span className="album-by">{second}</span>
    </Link>
  )
}

function ArtistRow({ artist }: { artist: Artist }) {
  return (
    <div className="artist">
      <Link to={artistPath(artist.name)} className="song-names">
        <span className="song-title">{artist.name}</span>
        <span className="song-by">{counted(artist.albums.length)}</span>
      </Link>
      <span className="artist-covers">
        {artist.albums.slice(0, 4).map((album) => (
          <Link
            key={album.key}
            to={`/music/${album.key}`}
            aria-label={album.title}
            title={album.title}
          >
            <Art url={album.artUrl ?? null} size={40} drawn={drawnOf(album)} />
          </Link>
        ))}
      </span>
    </div>
  )
}

function drawnOf(album: AlbumCardFragment) {
  return { words: album.title, seed: seedOf(album.key) }
}

function Lately({
  title,
  albums,
}: {
  title: string
  albums: AlbumCardFragment[]
}) {
  if (albums.length < 3) return null

  return (
    <section>
      <h2 className="music-heading">{title}</h2>
      <div className="album-row">
        {albums.map((album) => (
          <AlbumTile key={album.key} album={album} />
        ))}
      </div>
    </section>
  )
}

function counted(albums: number): string {
  return albums === 1 ? '1 album' : `${albums} albums`
}

function useAllSongs() {
  const client = useXixo()

  return async (albums: AlbumCardFragment[]): Promise<Playable[]> => {
    const tracks: Playable[] = []
    for (const { key } of albums) {
      const { data } = await client.query(AlbumDocument, { key }).toPromise()
      tracks.push(...playables(data?.album))
    }

    return tracks
  }
}

export function ArtistPage() {
  const { name = '' } = useParams()
  const held = useQuery(AlbumsDocument)
  const found = useQuery(SongsDocument, { query: name }, { skip: !name })
  const player = usePlayer()
  const gather = useAllSongs()
  const [every, setEvery] = useState(false)
  const [gathering, setGathering] = useState(false)
  const [tracks, setTracks] = useState<Playable[]>([])

  const albums = albumsBy(name, held.data?.albums ?? [])
  const songs = once(songsBy(name, found.data?.tracks ?? []))
  const shown = albums[0]?.artist ?? songs[0]?.artist ?? name
  const here = tracks.some((track) => track.id === player.track?.id)
  const error = held.error ?? found.error

  useTitle(shown)

  if (error) {
    return (
      <Failed
        error={error}
        retry={() => {
          held.refetch()
          found.refetch()
        }}
      />
    )
  }
  if (!held.data || !found.data) {
    return <Loader size="sm" color="var(--accent)" />
  }
  if (albums.length === 0 && songs.length === 0) {
    return (
      <Text>
        xixo has no music by this artist.{' '}
        <Link to="/music">See all your music</Link>
      </Text>
    )
  }

  const listen = async () => {
    if (here) return player.toggle()

    setGathering(true)
    const all = await gather(albums)
    setGathering(false)
    const chosen =
      all.length > 0
        ? all
        : songs.map((song) => playable(song)).filter((track) => track !== null)
    setTracks(chosen)
    if (chosen.length > 0) player.play(chosen, null)
  }

  return (
    <Stack gap="var(--s5)" className="reading">
      <header className="show-head artist-head">
        <Art
          url={albums.map((album) => album.artUrl).find(Boolean) ?? null}
          drawn={{
            words: initialsOf(shown),
            seed: seedOf(shown),
            centered: true,
          }}
        />
        <h1>{shown}</h1>
        <Keys
          said={albums.length > 0 ? counted(albums.length) : lasting(songs)}
          here={here}
          disabled={gathering}
          onPlay={listen}
        />
      </header>

      {albums.length > 0 && (
        <section>
          <h2 className="music-heading">Albums</h2>
          <div className="albums">
            {albums.map((album) => (
              <AlbumTile
                key={album.key}
                album={album}
                by={album.year ? String(album.year) : 'Album'}
              />
            ))}
          </div>
        </section>
      )}

      {songs.length > 0 && (
        <section>
          <h2 className="music-heading">Songs</h2>
          <Found songs={every ? songs : songs.slice(0, FEW)} albums={albums} />
          {songs.length > FEW && (
            <button
              type="button"
              className="chip"
              onClick={() => setEvery(!every)}
            >
              {every ? 'Show fewer songs' : 'Show more songs'}
            </button>
          )}
        </section>
      )}
    </Stack>
  )
}

function QueueMenu({ tracks }: { tracks: Playable[] }) {
  const player = usePlayer()

  return (
    <Menu position="bottom-end" withinPortal>
      <Menu.Target>
        <ActionIcon
          variant="transparent"
          className="song-more"
          aria-label="More"
          title="More"
          disabled={tracks.length === 0}
        >
          <IconDots size={18} />
        </ActionIcon>
      </Menu.Target>
      <Menu.Dropdown>
        <Menu.Item onClick={() => player.line(tracks, true)}>
          Play next
        </Menu.Item>
        <Menu.Item onClick={() => player.line(tracks, false)}>
          Add to queue
        </Menu.Item>
      </Menu.Dropdown>
    </Menu>
  )
}

function Keys({
  said,
  here,
  disabled,
  tracks,
  onPlay,
}: {
  said: string
  here: boolean
  disabled: boolean
  tracks?: Playable[]
  onPlay: () => void
}) {
  const player = usePlayer()
  const playing = here && player.playing

  return (
    <div className="album-keys">
      <span className="song-by">{said}</span>
      {tracks && <QueueMenu tracks={tracks} />}
      <button
        type="button"
        className="album-shuffle"
        aria-label="Shuffle"
        aria-pressed={player.queue.shuffled}
        data-on={player.queue.shuffled}
        onClick={player.shuffle}
      >
        <IconArrowsShuffle size={24} />
      </button>
      <button
        type="button"
        className="player-play album-play"
        aria-label={playing ? 'Pause' : 'Play'}
        disabled={disabled}
        onClick={onPlay}
      >
        {playing ? (
          <IconPlayerPauseFilled size={24} />
        ) : (
          <IconPlayerPlayFilled size={24} />
        )}
      </button>
    </div>
  )
}

function Found({
  songs,
  albums,
}: {
  songs: SongFragment[]
  albums: AlbumCardFragment[]
}) {
  const covers = new Map(albums.map((album) => [album.key, artOf(album)]))
  const client = useXixo()
  const { play } = usePlayer()

  const listen = async (song: SongFragment, alone: Playable) => {
    if (song.albumKey) {
      const { data } = await client
        .query(AlbumDocument, { key: song.albumKey })
        .toPromise()
      const tracks = playables(data?.album, song.id)
      const place = tracks.findIndex((track) => track.id === song.id)

      if (place >= 0) return play(tracks, place)
    }

    play([alone], 0)
  }

  return (
    <ol className="songs">
      {songs.map((song) => (
        <SongRow
          key={song.id}
          song={song}
          under={[song.artist, song.album].filter(Boolean).join(' · ')}
          track={playable(song)}
          cover={
            covers.get(song.albumKey ?? '') ?? song.feed.thumbnailUrl ?? null
          }
          onPlay={(track) => listen(song, track)}
        />
      ))}
    </ol>
  )
}

function playables(
  album: (AlbumCardFragment & { tracks: SongFragment[] }) | null | undefined,
  wanted?: string,
): Playable[] {
  if (!album) return []

  return once(album.tracks, wanted)
    .map((song) => playable(song, album.artUrl))
    .filter((track) => track !== null)
}

export function AlbumPage() {
  const { key = '' } = useParams()
  const { data, loading, error, refetch } = useQuery(AlbumDocument, { key })
  const everything = useQuery(AlbumsDocument)
  const player = usePlayer()
  const album = data?.album

  useTitle(album?.title ?? 'Music')

  if (error) return <Failed error={error} retry={refetch} />
  if (!data && loading) return <Loader size="sm" color="var(--accent)" />
  if (!album) {
    return (
      <Text>
        This album is not here. <Link to="/music">See all your music</Link>
      </Text>
    )
  }

  const songs = once(album.tracks)
  const tracks = playables(album)
  const more = album.artist
    ? albumsBy(album.artist, everything.data?.albums ?? []).filter(
        (other) => other.key !== album.key,
      )
    : []
  const here = tracks.some((track) => track.id === player.track?.id)
  const discs = new Set(songs.map((song) => song.disc ?? 1))

  return (
    <Stack gap="var(--s5)" className="reading">
      <header className="show-head">
        <div className="album-hero">
          <Art
            url={album.artUrl ?? null}
            drawn={{ words: '', seed: seedOf(album.key) }}
          />
          <div className="album-hero-words">
            <h1>{album.title}</h1>
            {album.artist && (
              <Link className="show-by" to={artistPath(album.artist)}>
                {album.artist}
              </Link>
            )}
            <p>{['Album', album.year].filter(Boolean).join(' · ')}</p>
          </div>
        </div>
        <Keys
          said={lasting(songs)}
          here={here}
          disabled={tracks.length === 0}
          tracks={tracks}
          onPlay={() => (here ? player.toggle() : player.play(tracks, null))}
        />
      </header>

      <ol className="songs">
        {songs.map((song, place) => {
          const disc = song.disc ?? 1
          const opens =
            discs.size > 1 &&
            (place === 0 || (songs[place - 1].disc ?? 1) !== disc)

          return (
            <SongRow
              key={song.id}
              song={song}
              above={opens ? `Disc ${disc}` : undefined}
              number={song.number ?? undefined}
              under={song.artist ?? album.artist ?? ''}
              track={playable(song, album.artUrl)}
              onPlay={(track) =>
                player.play(
                  tracks,
                  tracks.findIndex((held) => held.id === track.id),
                )
              }
            />
          )
        })}
      </ol>

      {more.length > 0 && (
        <section>
          <h2 className="music-heading">More by {album.artist}</h2>
          <div className="album-row">
            {more.map((other) => (
              <AlbumTile
                key={other.key}
                album={other}
                by={other.year ? String(other.year) : 'Album'}
              />
            ))}
          </div>
        </section>
      )}
    </Stack>
  )
}

function SongRow({
  song,
  track,
  under,
  above,
  number,
  cover,
  onPlay,
}: {
  song: SongFragment
  track: Playable | null
  under: string
  above?: string
  number?: number
  cover?: string | null
  onPlay: (track: Playable) => void
}) {
  const player = usePlayer()
  const on = player.track?.id === song.id

  return (
    <li>
      {above && <div className="songs-disc">{above}</div>}
      {track && <QueueMenu tracks={[track]} />}
      <button
        type="button"
        className="song"
        data-covered={cover !== undefined}
        data-on={on}
        disabled={!track}
        title={track ? undefined : 'This file is not available right now.'}
        onClick={() => {
          if (on) player.toggle()
          else if (track) onPlay(track)
        }}
      >
        <span className="song-number figure">
          {on ? (
            <IconVolume
              size={16}
              aria-label={player.playing ? 'Playing' : 'Paused'}
            />
          ) : cover !== undefined ? (
            <Art url={cover} size={48} />
          ) : (
            number
          )}
        </span>
        <span className="song-names">
          <span className="song-title">{song.title}</span>
          <span className="song-by">{under}</span>
        </span>
        <span className="song-length figure">
          {song.seconds ? clock(song.seconds) : ''}
        </span>
      </button>
    </li>
  )
}
