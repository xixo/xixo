import { Button, Loader, Stack, Text, TextInput } from '@mantine/core'
import {
  IconMicrophone,
  IconPlayerPauseFilled,
  IconPlayerPlayFilled,
  IconPlaylistAdd,
  IconSearch,
} from '@tabler/icons-react'
import { useState } from 'react'
import { Link, useParams } from 'react-router-dom'
import { EpisodePageDocument, PlayNextDocument } from 'xixo'
import { useQuery } from 'xixo/react'
import { useTitle } from '../hooks/useTitle'
import { clock } from '../music'
import { listened, playableEpisode } from '../podcasts'
import { dated } from '../when'
import { Failed } from './Failed'
import { Art, usePlayer } from './Player'
import { useAloud, useSay } from './Say'

export function EpisodePage() {
  const { episode: id = '' } = useParams()
  const player = usePlayer()
  const say = useSay()
  const [typed, setTyped] = useState('')
  const { data, loading, error, refetch } = useQuery(EpisodePageDocument, {
    id,
  })
  const next = useAloud(
    PlayNextDocument,
    'That episode could not be put in Up next.',
  )
  const episode = data?.episode

  useTitle(episode?.title ?? 'Podcasts')

  if (!data && error) return <Failed error={error} retry={refetch} />
  if (!data && loading) return <Loader size="sm" color="var(--accent)" />
  if (!episode) {
    return (
      <Text>
        This episode is not here.{' '}
        <Link to="/podcasts">See all your podcasts</Link>
      </Text>
    )
  }

  const show = episode.podcast
  const track = playableEpisode(episode, show)
  const here = player.track?.id === track.id
  const words = typed.toLowerCase().split(/\s+/).filter(Boolean)
  const moments = episode.moments.filter((moment) =>
    words.every((word) => moment.words.toLowerCase().includes(word)),
  )
  const about = [
    episode.publishedAt && dated(episode.publishedAt),
    listened(episode),
  ]

  return (
    <Stack gap="var(--s6)" className="reading">
      <header className="episode-head">
        <Link to={`/podcasts/${show.id}`} className="episode-show">
          <Art url={show.artUrl ?? null} size={56} blank={IconMicrophone} />
          <span className="song-names">
            <span className="episode-title">{show.title}</span>
            <span className="song-by">{about.filter(Boolean).join(' · ')}</span>
          </span>
        </Link>
        <h1>{episode.title}</h1>
        {episode.feedId && (
          <Link to={`/items/${episode.feedId}?file=1`} className="video-file">
            Show file
          </Link>
        )}
        <div className="album-keys">
          <Button
            variant="default"
            leftSection={
              here && player.playing ? (
                <IconPlayerPauseFilled size={16} />
              ) : (
                <IconPlayerPlayFilled size={16} />
              )
            }
            onClick={() => (here ? player.toggle() : player.play([track], 0))}
          >
            {here && player.playing ? 'Pause' : 'Play'}
          </Button>
          <Button
            variant="default"
            leftSection={<IconPlaylistAdd size={18} />}
            loading={next.loading}
            onClick={async () => {
              if (await next.execute({ id }))
                say({ text: 'This episode plays next.' })
            }}
          >
            Play next
          </Button>
        </div>
      </header>

      {episode.gist && (
        <section className="episode-part">
          <h2 className="music-heading">In one minute</h2>
          <p>{episode.gist}</p>
        </section>
      )}

      {episode.chapters.length > 0 && (
        <section className="episode-part">
          <h2 className="music-heading">Chapters</h2>
          <ol className="moments">
            {episode.chapters.map((chapter) => (
              <li key={chapter.at}>
                <button
                  type="button"
                  onClick={() => player.playFrom(track, chapter.at)}
                >
                  <span className="figure">{clock(chapter.at)}</span>
                  <span>{chapter.title}</span>
                </button>
              </li>
            ))}
          </ol>
        </section>
      )}

      {episode.description && (
        <section className="episode-part">
          <h2 className="music-heading">Notes</h2>
          <p className="show-about">{episode.description}</p>
        </section>
      )}

      {episode.moments.length > 0 && (
        <section className="episode-part">
          <h2 className="music-heading">Transcript</h2>
          <TextInput
            radius="xl"
            aria-label="Find in this episode"
            placeholder="Find in this episode"
            leftSection={<IconSearch size={16} />}
            value={typed}
            onChange={(event) => setTyped(event.currentTarget.value)}
          />
          {moments.length === 0 && (
            <Text c="dimmed" mt="var(--s3)">
              Nothing in this episode matches that.
            </Text>
          )}
          <ol className="moments">
            {moments.map((moment) => (
              <li key={moment.id}>
                <button
                  type="button"
                  onClick={() => player.playFrom(track, moment.at)}
                >
                  <span className="figure">{clock(moment.at)}</span>
                  <span>{moment.words}</span>
                </button>
              </li>
            ))}
          </ol>
        </section>
      )}
    </Stack>
  )
}
