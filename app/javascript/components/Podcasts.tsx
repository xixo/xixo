import { Button, Loader, Stack, Text, TextInput } from '@mantine/core'
import { useDebouncedValue } from '@mantine/hooks'
import {
  IconDownload,
  IconMicrophone,
  IconPlayerPauseFilled,
  IconPlayerPlayFilled,
  IconRefresh,
  IconSearch,
} from '@tabler/icons-react'
import { useEffect, useRef, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import {
  type EpisodeFieldsFragment,
  FollowPodcastDocument,
  FoundPodcastsDocument,
  type PodcastCardFragment,
  PodcastDocument,
  PodcastsDocument,
  SaveEpisodeDocument,
  UnfollowPodcastDocument,
} from 'xixo'
import { useQuery } from 'xixo/react'
import { useTitle } from '../hooks/useTitle'
import { isLink, listened, named, playableEpisode } from '../podcasts'
import { dated } from '../when'
import { Failed } from './Failed'
import { Art, usePlayer } from './Player'
import { useAloud } from './Say'

const PAGE = 50
const LOOK_AGAIN = 4000
const COVER_LOOKS = 5

export function Podcasts() {
  useTitle('Podcasts')
  const navigate = useNavigate()
  const [typed, setTyped] = useState('')
  const wanted = typed.trim()
  const link = isLink(wanted)
  const [term] = useDebouncedValue(link ? '' : wanted, 400)
  const { data, loading, error, refetch } = useQuery(PodcastsDocument)
  const found = useQuery(FoundPodcastsDocument, { term }, { skip: !term })
  const follow = useAloud(
    FollowPodcastDocument,
    'That show could not be followed.',
  )
  const [asked, setAsked] = useState<string | null>(null)

  const all = data?.podcasts ?? []
  const shows = link ? all : named(all, wanted)
  const searching = Boolean(wanted) && !link
  const settled = searching && term === wanted && !found.loading
  const here = new Set(shows.map((show) => show.id))
  const matches = searching && term ? (found.data?.foundPodcasts ?? []) : []
  const results = matches.filter(
    (show) => !show.podcastId || !here.has(show.podcastId),
  )

  const start = async (address: string) => {
    setAsked(address)
    const answer = await follow.execute({ address })
    setAsked(null)
    const id = answer?.followPodcast?.podcast.id
    if (id) navigate(`/podcasts/${id}`)
  }

  return (
    <Stack gap="var(--s5)">
      <header className="music-head">
        <div className="catalog-total">
          {data && (
            <>
              <span className="figure">{shows.length.toLocaleString()}</span>{' '}
              {shows.length === 1 ? 'show' : 'shows'}
            </>
          )}
        </div>
        <form
          className="follow"
          onSubmit={(event) => {
            event.preventDefault()
            if (link && !follow.loading) start(wanted)
          }}
        >
          <TextInput
            radius="xl"
            aria-label="Find a show, or paste its link"
            placeholder="Find a show, or paste its link"
            leftSection={<IconSearch size={16} />}
            value={typed}
            onChange={(event) => setTyped(event.currentTarget.value)}
          />
          {link && (
            <Button type="submit" loading={asked === wanted}>
              Follow
            </Button>
          )}
        </form>
      </header>

      {error && <Failed error={error} retry={refetch} />}
      {!data && loading && <Loader size="sm" color="var(--accent)" />}

      {shows.length > 0 && (
        <section>
          {searching && <h2 className="music-heading">Your shows</h2>}
          <div className="albums">
            {shows.map((show) => (
              <Link key={show.id} to={`/podcasts/${show.id}`} className="album">
                <Art url={show.artUrl ?? null} blank={IconMicrophone} />
                <span className="album-title">{show.title}</span>
                <span className="album-by">
                  {show.latestAt ? dated(show.latestAt) : show.author}
                </span>
              </Link>
            ))}
          </div>
        </section>
      )}

      {searching && (
        <section>
          <h2 className="music-heading">Apple Podcasts</h2>
          {found.error && settled && (
            <Failed error={found.error} retry={found.refetch} />
          )}
          {!settled && results.length === 0 && (
            <Loader size="sm" color="var(--accent)" />
          )}
          {settled && !found.error && results.length === 0 && (
            <Text c="dimmed">
              {matches.length > 0
                ? 'No other show matches that.'
                : 'No show matches that.'}
            </Text>
          )}
          <ul className="found-shows">
            {results.map((show) => (
              <li key={show.address}>
                <Art
                  url={show.artUrl ?? null}
                  size={56}
                  blank={IconMicrophone}
                />
                <div className="found-names">
                  <span className="episode-title">{show.title}</span>
                  <span className="song-by">{show.author}</span>
                </div>
                {show.podcastId ? (
                  <Button
                    variant="default"
                    component={Link}
                    to={`/podcasts/${show.podcastId}`}
                    aria-label={`Open ${show.title}`}
                  >
                    Open
                  </Button>
                ) : (
                  <Button
                    variant="default"
                    loading={asked === show.address}
                    disabled={follow.loading}
                    aria-label={`Follow ${show.title}`}
                    onClick={() => start(show.address)}
                  >
                    Follow
                  </Button>
                )}
              </li>
            ))}
          </ul>
        </section>
      )}

      {data && all.length === 0 && !wanted && (
        <Text c="dimmed">
          No podcasts yet. Find a show by name, or paste its link. xixo saves
          each new episode to your storage.
        </Text>
      )}
    </Stack>
  )
}

export function PodcastPage() {
  const { id = '' } = useParams()
  const navigate = useNavigate()
  const { kept } = usePlayer()
  const looks = useRef(0)
  const [saved, setSaved] = useState(false)
  const [limit, setLimit] = useState(PAGE)
  const { data, loading, error, refetch } = useQuery(PodcastDocument, {
    id,
    saved,
    limit,
  })
  const unfollow = useAloud(
    UnfollowPodcastDocument,
    'xixo could not stop following that show.',
  )
  const follow = useAloud(
    FollowPodcastDocument,
    'That show could not be followed.',
  )
  const show = data?.podcast
  const saving = show?.episodes.some((episode) => episode.state === 'saving')

  const bare = Boolean(show && !show.artUrl)

  useTitle(show?.title ?? 'Podcasts')

  useEffect(() => {
    if (!saving && !bare) return

    const timer = setInterval(() => {
      if (!saving && ++looks.current >= COVER_LOOKS) clearInterval(timer)
      refetch()
    }, LOOK_AGAIN)
    return () => clearInterval(timer)
  }, [saving, bare, refetch])

  useEffect(() => {
    if (kept > 0) refetch()
  }, [kept, refetch])

  if (!data && error) return <Failed error={error} retry={refetch} />
  if (!data && loading) return <Loader size="sm" color="var(--accent)" />
  if (!show) {
    return (
      <Text>
        This show is not here. <Link to="/podcasts">See all your podcasts</Link>
      </Text>
    )
  }

  const stop = async () => {
    const answer = await unfollow.execute({ id })
    if (!answer) return
    if (answer.unfollowPodcast?.podcast) refetch()
    else navigate('/podcasts')
  }

  const again = async () => {
    const answer = await follow.execute({ id })
    if (answer) refetch()
  }

  return (
    <Stack gap="var(--s5)">
      <header className="album-head">
        <Art url={show.artUrl ?? null} blank={IconMicrophone} />
        <div>
          <Link to="/podcasts" className="eyebrow">
            Podcasts
          </Link>
          <h1>{show.title}</h1>
          {show.author && <p>{show.author}</p>}
          <div className="album-keys">
            <Button
              variant="default"
              loading={unfollow.loading || follow.loading}
              onClick={show.following ? stop : again}
            >
              {show.following ? 'Stop following' : 'Follow'}
            </Button>
          </div>
        </div>
      </header>

      {show.description && <p className="show-about">{show.description}</p>}
      {show.error && (
        <Text c="var(--bad)" size="sm">
          xixo could not check this show for new episodes. {show.error}
        </Text>
      )}
      {error && <Failed error={error} retry={refetch} />}

      <fieldset className="show-pick" aria-label="Episodes to show">
        {[false, true].map((only) => (
          <button
            key={String(only)}
            type="button"
            className="chip"
            data-on={saved === only}
            aria-pressed={saved === only}
            onClick={() => setSaved(only)}
          >
            {only ? 'Saved' : 'All episodes'}
          </button>
        ))}
      </fieldset>

      {show.episodes.length === 0 && (
        <Text c="dimmed">No saved episodes yet.</Text>
      )}

      <ol className="episodes">
        {show.episodes.map((episode) => (
          <EpisodeRow
            key={episode.id}
            episode={episode}
            show={show}
            onChanged={refetch}
          />
        ))}
      </ol>

      {show.episodes.length === limit && (
        <div>
          <Button
            variant="default"
            loading={loading}
            onClick={() => setLimit(limit + PAGE)}
          >
            Load more
          </Button>
        </div>
      )}
    </Stack>
  )
}

function EpisodeRow({
  episode,
  show,
  onChanged,
}: {
  episode: EpisodeFieldsFragment
  show: PodcastCardFragment
  onChanged: () => void
}) {
  const [open, setOpen] = useState(false)
  const about = [
    episode.publishedAt && dated(episode.publishedAt),
    listened(episode),
  ]

  return (
    <li className="episode">
      <EpisodeKey episode={episode} show={show} onChanged={onChanged} />
      <div className="episode-body">
        <span className="episode-title">{episode.title}</span>
        <span className="song-by">{about.filter(Boolean).join(' · ')}</span>
        {episode.state === 'failed' && (
          <span className="episode-error">
            This episode was not saved. {episode.error}
          </span>
        )}
        {episode.description && (
          <button
            type="button"
            className="episode-about"
            data-open={open}
            aria-expanded={open}
            onClick={() => setOpen((was) => !was)}
          >
            {episode.description}
          </button>
        )}
      </div>
    </li>
  )
}

function EpisodeKey({
  episode,
  show,
  onChanged,
}: {
  episode: EpisodeFieldsFragment
  show: PodcastCardFragment
  onChanged: () => void
}) {
  const player = usePlayer()
  const save = useAloud(SaveEpisodeDocument, 'That episode could not be saved.')
  const track = playableEpisode(episode, show)

  if (track) {
    const here = player.track?.id === track.id
    const playing = here && player.playing

    return (
      <button
        type="button"
        className="episode-key"
        data-on={here}
        aria-label={`${playing ? 'Pause' : 'Play'} ${episode.title}`}
        onClick={() => (here ? player.toggle() : player.play([track], 0))}
      >
        {playing ? (
          <IconPlayerPauseFilled size={18} />
        ) : (
          <IconPlayerPlayFilled size={18} />
        )}
      </button>
    )
  }

  if (save.loading || episode.state === 'saving') {
    return (
      <span className="episode-key" role="status" aria-label="Saving">
        <Loader size={16} color="var(--accent)" />
      </span>
    )
  }

  const failed = episode.state === 'failed'
  const gone = episode.state === 'saved'

  return (
    <button
      type="button"
      className="episode-key"
      disabled={gone}
      title={gone ? 'This file is not available right now.' : 'Save episode'}
      aria-label={`${failed ? 'Try again to save' : 'Save'} ${episode.title}`}
      onClick={async () => {
        await save.execute({ id: episode.id })
        onChanged()
      }}
    >
      {failed ? <IconRefresh size={18} /> : <IconDownload size={18} />}
    </button>
  )
}
