import { Loader, Stack, Text } from '@mantine/core'
import {
  IconDeviceTv,
  IconMovie,
  IconPlayerPlayFilled,
} from '@tabler/icons-react'
import { type ComponentType, useState } from 'react'
import { Link, useParams, useSearchParams } from 'react-router-dom'
import {
  type ShownCardFragment,
  ShownDocument,
  type ShownQuery,
  ShowsDocument,
} from 'xixo'
import { useQuery } from 'xixo/react'
import { useTitle } from '../hooks/useTitle'
import { folded } from '../library'
import { Failed } from './Failed'
import { Nothing } from './Grouped'
import { type Video, VideoPlayer, videoOf } from './VideoPlayer'

type Kind = 'movie' | 'episode'
type Episode = NonNullable<ShownQuery['shown']>['episodes'][number]

export function Videos() {
  const [params, setParams] = useSearchParams()
  const kind: Kind = params.get('by') === 'tv' ? 'episode' : 'movie'
  const typed = params.get('q') ?? ''
  const held = useQuery(ShowsDocument, { kind })
  const listed = held.data?.shows ?? []
  const shown = matching(listed, typed)
  const searching = typed.trim() !== ''

  useTitle(kind === 'movie' ? 'Movies' : 'TV shows')

  const pick = (chosen: Kind) =>
    setParams(
      (now) => {
        if (chosen === 'episode') now.set('by', 'tv')
        else now.delete('by')
        return now
      },
      { replace: true },
    )

  return (
    <Stack gap="var(--s5)">
      <div className="music-sort">
        <button
          type="button"
          className="chip"
          aria-pressed={kind === 'movie'}
          data-on={kind === 'movie'}
          onClick={() => pick('movie')}
        >
          Movies
        </button>
        <button
          type="button"
          className="chip"
          aria-pressed={kind === 'episode'}
          data-on={kind === 'episode'}
          onClick={() => pick('episode')}
        >
          TV shows
        </button>
      </div>

      {held.error && <Failed error={held.error} retry={held.refetch} />}
      {!held.data && held.loading && <Loader size="sm" color="var(--accent)" />}

      {shown.length > 0 && (
        <div className="posters">
          {shown.map((item) => (
            <PosterTile key={item.key} item={item} />
          ))}
        </div>
      )}

      {held.data && shown.length === 0 && (
        <Nothing
          icon={kind === 'movie' ? IconMovie : IconDeviceTv}
          title={
            searching
              ? 'Nothing matches that'
              : kind === 'movie'
                ? 'No movies yet'
                : 'No TV shows yet'
          }
        >
          {searching
            ? null
            : kind === 'movie'
              ? 'A video named with its title and year, such as Inception (2010), shows up here.'
              : 'A video named with its show and episode, such as The Office S02E03, shows up here.'}
        </Nothing>
      )}
    </Stack>
  )
}

export function matching(
  listed: ShownCardFragment[],
  typed: string,
): ShownCardFragment[] {
  const words = folded(typed).split(/\s+/).filter(Boolean)
  if (words.length === 0) return listed

  return listed.filter((item) => {
    const said = folded(`${item.title} ${item.year ?? ''}`)
    return words.every((word) => said.includes(word))
  })
}

function PosterTile({ item }: { item: ShownCardFragment }) {
  return (
    <Link to={`/videos/${item.key}`} className="poster-tile">
      <Poster item={item} />
      <span className="album-title">{item.title}</span>
      <span className="album-by">{bylineOf(item)}</span>
    </Link>
  )
}

function Poster({ item }: { item: ShownCardFragment }) {
  const url = item.posterUrl ?? item.feed?.thumbnailUrl ?? null
  const [broken, setBroken] = useState<string | null>(null)
  const Blank: ComponentType<{ size: number }> =
    item.kind === 'movie' ? IconMovie : IconDeviceTv

  return url && url !== broken ? (
    <img
      className="poster"
      src={url}
      alt=""
      loading="lazy"
      onError={() => setBroken(url)}
    />
  ) : (
    <span className="poster poster-blank">
      <Blank size={40} />
    </span>
  )
}

export function bylineOf(item: ShownCardFragment): string {
  if (item.kind === 'movie') return item.year ? String(item.year) : ''

  const episodes = item.count === 1 ? '1 episode' : `${item.count} episodes`
  return [item.year, episodes].filter(Boolean).join(' · ')
}

export function minutes(total: number | null | undefined): string | null {
  if (!total) return null
  const hours = Math.floor(total / 60)
  const left = total % 60
  if (hours === 0) return `${left} min`
  return left === 0 ? `${hours} h` : `${hours} h ${left} min`
}

export function seasonsOf(episodes: Episode[]): [number | null, Episode[]][] {
  const seasons = new Map<number | null, Episode[]>()
  for (const episode of episodes) {
    const held = seasons.get(episode.season ?? null) ?? []
    held.push(episode)
    seasons.set(episode.season ?? null, held)
  }
  return [...seasons.entries()]
}

function seasonName(season: number | null): string {
  if (season === null) return 'Other episodes'
  return season === 0 ? 'Specials' : `Season ${season}`
}

export function ShownPage() {
  const { key = '' } = useParams()
  const held = useQuery(ShownDocument, { key })
  const item = held.data?.shown
  const [playing, setPlaying] = useState<Video | null>(null)

  useTitle(item?.title ?? 'Watch')

  if (held.error) return <Failed error={held.error} retry={held.refetch} />
  if (!held.data) return <Loader size="sm" color="var(--accent)" />
  if (!item) {
    return (
      <Text>
        xixo has no movie or show here.{' '}
        <Link to="/videos">See all of them</Link>
      </Text>
    )
  }

  const said = [
    item.year,
    minutes(item.runtime),
    item.genres.slice(0, 3).join(', '),
  ].filter(Boolean)
  const movie = item.kind === 'movie'
  const first = item.episodes[0]
  const named = (episode: Episode) =>
    movie
      ? item.title
      : `${item.title} · ${episode.title ?? episodeLabel(episode)}`
  const play = (episode: Episode) =>
    setPlaying(videoOf(episode.feed.references, named(episode)))

  return (
    <Stack gap="var(--s5)" className="reading">
      <header className="show-head video-head">
        <Poster item={item} />
        <h1>{item.title}</h1>
        {said.length > 0 && <Text c="dimmed">{said.join(' · ')}</Text>}
        {first && videoOf(first.feed.references) && (
          <button
            type="button"
            className="video-play"
            onClick={() => play(first)}
          >
            <IconPlayerPlayFilled size={18} aria-hidden />
            {movie ? 'Play' : `Play ${episodeLabel(first)}`}
          </button>
        )}
        {first && movie && (
          <Link to={`/items/${first.feed.id}`} className="video-file">
            Show file
          </Link>
        )}
      </header>

      {playing && (
        <VideoPlayer video={playing} onClose={() => setPlaying(null)} />
      )}

      {item.summary && <p className="video-summary">{item.summary}</p>}

      {item.directors.length > 0 && (
        <Text>Directed by {item.directors.join(', ')}</Text>
      )}

      {item.cast.length > 0 && (
        <section>
          <h2 className="music-heading">Cast</h2>
          <ul className="video-cast">
            {item.cast.map((person) => (
              <li key={`${person.name}-${person.as ?? ''}`}>
                <span>{person.name}</span>
                {person.as && <span className="dim">{person.as}</span>}
              </li>
            ))}
          </ul>
        </section>
      )}

      {!movie &&
        seasonsOf(item.episodes).map(([season, episodes]) => (
          <section key={season ?? 'other'}>
            <h2 className="music-heading">{seasonName(season)}</h2>
            <ol className="video-episodes">
              {episodes.map((episode) => (
                <li key={episode.id}>
                  <button
                    type="button"
                    disabled={!videoOf(episode.feed.references)}
                    onClick={() => play(episode)}
                  >
                    <span className="video-number">{episode.episode}</span>
                    <span className="song-names">
                      <span className="song-title">
                        {episode.title ?? `Episode ${episode.episode}`}
                      </span>
                      {(episode.aired || episode.seconds) && (
                        <span className="song-by">
                          {[
                            episode.aired && aired(episode.aired),
                            minutes(
                              episode.seconds
                                ? Math.round(episode.seconds / 60)
                                : null,
                            ),
                          ]
                            .filter(Boolean)
                            .join(' · ')}
                        </span>
                      )}
                    </span>
                  </button>
                  <Link
                    to={`/items/${episode.feed.id}`}
                    className="video-file"
                    aria-label={`Show the file of ${episode.title ?? `Episode ${episode.episode}`}`}
                  >
                    File
                  </Link>
                </li>
              ))}
            </ol>
          </section>
        ))}

      {movie && item.count > 1 && (
        <Text c="dimmed">xixo has {item.count} copies of this movie.</Text>
      )}

      {item.found && (
        <Text size="sm" c="dimmed">
          {movie ? (
            <>
              Details from{' '}
              <a
                href="https://www.wikidata.org"
                target="_blank"
                rel="noreferrer"
              >
                Wikidata
              </a>{' '}
              and{' '}
              <a
                href="https://en.wikipedia.org"
                target="_blank"
                rel="noreferrer"
              >
                Wikipedia
              </a>
              .
            </>
          ) : (
            <>
              Details from{' '}
              <a href="https://www.tvmaze.com" target="_blank" rel="noreferrer">
                TVmaze
              </a>
              , shared under CC BY-SA.
            </>
          )}
        </Text>
      )}
    </Stack>
  )
}

function episodeLabel(episode: Episode): string {
  return episode.season != null
    ? `S${episode.season} E${episode.episode}`
    : 'the first episode'
}

function aired(day: string): string {
  return new Date(`${day}T12:00:00`).toLocaleDateString(undefined, {
    year: 'numeric',
    month: 'short',
    day: 'numeric',
  })
}
