import { Loader, Stack, Text, TextInput } from '@mantine/core'
import { useDebouncedValue } from '@mantine/hooks'
import {
  IconArrowsShuffle,
  IconPlayerPauseFilled,
  IconPlayerPlayFilled,
  IconSearch,
  IconVolume,
} from '@tabler/icons-react'
import { useState } from 'react'
import { Link, useParams } from 'react-router-dom'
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
  artOf,
  bylineOf,
  clock,
  lasting,
  matching,
  type Playable,
  playable,
} from '../music'
import { Failed } from './Failed'
import { Art, usePlayer } from './Player'

export function Music() {
  useTitle('Music')
  const [typed, setTyped] = useState('')
  const [term] = useDebouncedValue(typed.trim(), 250)
  const albums = useQuery(AlbumsDocument)
  const found = useQuery(SongsDocument, { query: term }, { skip: !term })

  const shown = matching(albums.data?.albums ?? [], typed)
  const songs = term && typed.trim() ? (found.data?.tracks ?? []) : []

  return (
    <Stack gap="var(--s5)">
      <header className="music-head">
        <div className="catalog-total">
          {albums.data && (
            <>
              <span className="figure">{shown.length.toLocaleString()}</span>{' '}
              {shown.length === 1 ? 'album' : 'albums'}
            </>
          )}
        </div>
        <TextInput
          className="music-find"
          radius="xl"
          aria-label="Find a song or an album"
          placeholder="Find a song or an album"
          leftSection={<IconSearch size={16} />}
          value={typed}
          onChange={(event) => setTyped(event.currentTarget.value)}
        />
      </header>

      {albums.error && <Failed error={albums.error} retry={albums.refetch} />}
      {found.error && <Failed error={found.error} retry={found.refetch} />}
      {!albums.data && albums.loading && (
        <Loader size="sm" color="var(--accent)" />
      )}

      {songs.length > 0 && (
        <section>
          <h2 className="music-heading">Songs</h2>
          <Found songs={songs} />
        </section>
      )}

      {shown.length > 0 && (
        <section>
          {songs.length > 0 && <h2 className="music-heading">Albums</h2>}
          <div className="albums">
            {shown.map((album) => (
              <Link
                key={album.key}
                to={`/music/${album.key}`}
                className="album"
              >
                <Art url={artOf(album)} />
                <span className="album-title">{album.title}</span>
                <span className="album-by">{bylineOf(album)}</span>
              </Link>
            ))}
          </div>
        </section>
      )}

      {albums.data &&
        shown.length === 0 &&
        songs.length === 0 &&
        !found.loading && (
          <Text c="dimmed">
            {typed.trim()
              ? 'No song or album matches that.'
              : 'No music yet. Songs with an album or artist tag show up here.'}
          </Text>
        )}
    </Stack>
  )
}

function Found({ songs }: { songs: SongFragment[] }) {
  const client = useXixo()
  const { play } = usePlayer()

  const listen = async (song: SongFragment, alone: Playable) => {
    if (song.albumKey) {
      const { data } = await client
        .query(AlbumDocument, { key: song.albumKey })
        .toPromise()
      const tracks = playables(data?.album)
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
          onPlay={(track) => listen(song, track)}
        />
      ))}
    </ol>
  )
}

function playables(
  album: (AlbumCardFragment & { tracks: SongFragment[] }) | null | undefined,
): Playable[] {
  if (!album) return []

  return album.tracks
    .map((song) => playable(song, album.artUrl))
    .filter((track) => track !== null)
}

export function AlbumPage() {
  const { key = '' } = useParams()
  const { data, loading, error, refetch } = useQuery(AlbumDocument, { key })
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

  const tracks = playables(album)
  const here = tracks.some((track) => track.id === player.track?.id)
  const discs = new Set(album.tracks.map((song) => song.disc ?? 1))
  const about = [album.artist, album.year, lasting(album.tracks)]

  return (
    <Stack gap="var(--s5)">
      <header className="album-head">
        <Art url={artOf(album)} />
        <div>
          <Link to="/music" className="eyebrow">
            Music
          </Link>
          <h1>{album.title}</h1>
          <p>{about.filter(Boolean).join(' · ')}</p>
          <div className="album-keys">
            <button
              type="button"
              className="player-play album-play"
              aria-label={here && player.playing ? 'Pause' : 'Play'}
              disabled={tracks.length === 0}
              onClick={() =>
                here ? player.toggle() : player.play(tracks, null)
              }
            >
              {here && player.playing ? (
                <IconPlayerPauseFilled size={24} />
              ) : (
                <IconPlayerPlayFilled size={24} />
              )}
            </button>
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
          </div>
        </div>
      </header>

      <ol className="songs">
        {album.tracks.map((song, place) => {
          const disc = song.disc ?? 1
          const opens =
            discs.size > 1 &&
            (place === 0 || (album.tracks[place - 1].disc ?? 1) !== disc)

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
    </Stack>
  )
}

function SongRow({
  song,
  track,
  under,
  above,
  number,
  onPlay,
}: {
  song: SongFragment
  track: Playable | null
  under: string
  above?: string
  number?: number
  onPlay: (track: Playable) => void
}) {
  const player = usePlayer()
  const on = player.track?.id === song.id

  return (
    <li>
      {above && <div className="songs-disc">{above}</div>}
      <button
        type="button"
        className="song"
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
