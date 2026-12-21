import { Button, Loader, Select, Stack, Text } from '@mantine/core'
import { useDebouncedValue } from '@mantine/hooks'
import { IconDownload, IconMicrophone, IconRefresh } from '@tabler/icons-react'
import { useEffect, useMemo, useRef, useState } from 'react'
import { Link, useNavigate, useParams, useSearchParams } from 'react-router-dom'
import {
  type EpisodeFieldsFragment,
  FollowPodcastDocument,
  FoundPodcastsDocument,
  OpenPodcastDocument,
  type PodcastCardFragment,
  PodcastDocument,
  PodcastsDocument,
  SaveEpisodeDocument,
  TopPodcastsDocument,
  UnfollowPodcastDocument,
} from 'xixo'
import { useQuery } from 'xixo/react'
import { useTitle } from '../hooks/useTitle'
import { isLink, listened, named } from '../podcasts'
import { dated } from '../when'
import { Failed } from './Failed'
import { Nothing } from './Grouped'
import { Art, usePlayer } from './Player'
import { PlayKey } from './PlayKey'
import { useAloud } from './Say'
import { ImportShows, Said, UpNext } from './UpNext'

const PAGE = 50
const LOOK_AGAIN = 4000
const COVER_LOOKS = 5

export function Podcasts() {
  useTitle('Podcasts')
  const navigate = useNavigate()
  const [params] = useSearchParams()
  const wanted = (params.get('q') ?? '').trim()
  const link = isLink(wanted)
  const [term] = useDebouncedValue(link ? '' : wanted, 400)
  const { data, loading, error, refetch } = useQuery(PodcastsDocument)
  const found = useQuery(FoundPodcastsDocument, { term }, { skip: !term })
  const follow = useAloud(
    FollowPodcastDocument,
    'That show could not be followed.',
  )
  const open = useAloud(OpenPodcastDocument, 'That show could not be opened.')
  const [asked, setAsked] = useState<string | null>(null)
  const [opening, setOpening] = useState<string | null>(null)
  const [followed, setFollowed] = useState<ReadonlyMap<string, string>>(
    () => new Map(),
  )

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
    if (!id) return
    setFollowed((was) => new Map(was).set(address, id))
    refetch()
  }

  const look = async (address: string) => {
    setOpening(address)
    const answer = await open.execute({ address })
    setOpening(null)
    const id = answer?.openPodcast?.podcast.id
    if (id) navigate(`/podcasts/${id}`)
  }

  return (
    <Stack gap="var(--s5)">
      {error && <Failed error={error} retry={refetch} />}
      {!data && loading && <Loader size="sm" color="var(--accent)" />}

      {link && (
        <div className="linked">
          <span className="player-title">{wanted}</span>
          <Button
            variant="default"
            loading={opening === wanted}
            onClick={() => look(wanted)}
          >
            Open
          </Button>
          <Button
            loading={asked === wanted}
            disabled={followed.has(wanted)}
            onClick={() => start(wanted)}
          >
            {followed.has(wanted) ? 'Following' : 'Follow'}
          </Button>
        </div>
      )}

      {searching && <Said term={wanted} />}
      {!wanted && <UpNext />}

      {shows.length > 0 && (
        <section>
          <h2 className="music-heading">Your shows</h2>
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
          <h2 className="music-heading">Shows</h2>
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
          <FoundShows
            shows={results}
            asked={asked}
            opening={opening}
            busy={open.loading || follow.loading}
            followed={followed}
            onOpen={look}
            onFollow={start}
          />
        </section>
      )}

      {data && !wanted && (
        <TopShows
          asked={asked}
          opening={opening}
          busy={open.loading || follow.loading}
          followed={followed}
          onOpen={look}
          onFollow={start}
        />
      )}

      {data && all.length === 0 && !wanted && (
        <Nothing icon={IconMicrophone} title="No podcasts yet">
          Find a show by name, or paste its link. xixo saves each new episode to
          your storage.
        </Nothing>
      )}

      {data && !wanted && (
        <div>
          <ImportShows onDone={refetch} />
        </div>
      )}
    </Stack>
  )
}

type Found = {
  title: string
  author?: string | null
  address: string
  artUrl?: string | null
  podcastId?: string | null
}

function FoundShows({
  shows,
  asked,
  opening,
  busy,
  followed,
  onOpen,
  onFollow,
}: {
  shows: Found[]
  asked: string | null
  opening: string | null
  busy: boolean
  followed: ReadonlyMap<string, string>
  onOpen: (address: string) => void
  onFollow: (address: string) => void
}) {
  const navigate = useNavigate()

  return (
    <ul className="found-shows">
      {shows.map((show) => (
        <li key={show.address}>
          <button
            type="button"
            className="found-open"
            aria-label={`Open ${show.title}`}
            aria-busy={opening === show.address}
            disabled={busy}
            onClick={() => {
              const kept = show.podcastId ?? followed.get(show.address)
              if (kept) navigate(`/podcasts/${kept}`)
              else onOpen(show.address)
            }}
          >
            <Art url={show.artUrl ?? null} size={56} blank={IconMicrophone} />
            <span className="found-names">
              <span className="episode-title">{show.title}</span>
              <span className="song-by">{show.author}</span>
            </span>
            {opening === show.address && (
              <Loader size={16} color="var(--accent)" />
            )}
          </button>
          {!show.podcastId &&
            (followed.has(show.address) ? (
              <Button variant="default" disabled>
                Following
              </Button>
            ) : (
              <Button
                variant="default"
                loading={asked === show.address}
                disabled={busy}
                aria-label={`Follow ${show.title}`}
                onClick={() => onFollow(show.address)}
              >
                Follow
              </Button>
            ))}
        </li>
      ))}
    </ul>
  )
}

const COUNTRY_KEY = 'xixo.podcast-country'
const REGIONS = new Intl.DisplayNames(['en'], { type: 'region' })

export function homeCountry(languages: readonly string[]) {
  const region = languages
    .map((language) => new Intl.Locale(language).maximize().region)
    .find(Boolean)
  return region?.toLowerCase() ?? 'us'
}

function countryOptions(codes: readonly string[]) {
  return codes
    .map((code) => ({
      value: code,
      label: REGIONS.of(code.toUpperCase()) ?? code,
    }))
    .sort((a, b) => a.label.localeCompare(b.label))
}

function TopShows(props: {
  asked: string | null
  opening: string | null
  busy: boolean
  followed: ReadonlyMap<string, string>
  onOpen: (address: string) => void
  onFollow: (address: string) => void
}) {
  const [country, setCountry] = useState(
    () => localStorage.getItem(COUNTRY_KEY) ?? homeCountry(navigator.languages),
  )
  const [category, setCategory] = useState<string | null>(null)
  const top = useQuery(TopPodcastsDocument, { country, category })
  const categories = top.data?.podcastCategories ?? []
  const shows = top.data?.topPodcasts ?? []
  const codes = top.data?.podcastCountries
  const countries = useMemo(() => countryOptions(codes ?? []), [codes])
  const shown = codes && !codes.includes(country) ? 'us' : country

  const choose = (code: string | null) => {
    if (!code) return
    localStorage.setItem(COUNTRY_KEY, code)
    setCountry(code)
  }

  return (
    <section className="top-shows">
      <div className="top-shows-head">
        <h2 className="music-heading">Top shows</h2>
        <Select
          aria-label="Country"
          size="xs"
          searchable
          allowDeselect={false}
          value={shown}
          onChange={choose}
          data={countries}
        />
      </div>
      {categories.length > 0 && (
        <div className="tokens top-categories">
          <button
            type="button"
            className="chip"
            data-on={category === null}
            onClick={() => setCategory(null)}
          >
            All
          </button>
          {categories.map((kind) => (
            <button
              key={kind.id}
              type="button"
              className="chip"
              data-on={category === kind.id}
              onClick={() => setCategory(kind.id)}
            >
              {kind.name}
            </button>
          ))}
        </div>
      )}
      {top.loading && shows.length === 0 && (
        <Loader size="sm" color="var(--accent)" />
      )}
      {top.error && !top.loading && (
        <Failed error={top.error} retry={top.refetch} />
      )}
      {!top.loading && !top.error && shows.length === 0 && (
        <Text c="dimmed">No shows are listed here.</Text>
      )}
      <FoundShows shows={shows} {...props} />
    </section>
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
    <Stack gap="var(--s5)" className="reading">
      <header className="show-head">
        <Art url={show.artUrl ?? null} blank={IconMicrophone} />
        <h1>{show.title}</h1>
        {show.author && <p className="show-by">{show.author}</p>}
        {show.description && <p className="show-about">{show.description}</p>}
      </header>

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
        <button
          type="button"
          className="token-act show-follow"
          disabled={unfollow.loading || follow.loading}
          onClick={show.following ? stop : again}
        >
          {show.following ? 'Stop following' : 'Follow'}
        </button>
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
  const about = [
    episode.publishedAt && dated(episode.publishedAt),
    listened(episode),
  ]

  return (
    <li className="episode">
      <PlayKey episode={episode} show={show} />
      <div className="episode-body">
        <Link
          className="episode-open"
          to={`/podcasts/${show.id}/${episode.id}`}
        >
          <span className="episode-title">{episode.title}</span>
          <span className="song-by">{about.filter(Boolean).join(' · ')}</span>
          {episode.description && (
            <span className="episode-about">{episode.description}</span>
          )}
        </Link>
        {episode.state === 'failed' && (
          <span className="episode-error">
            This episode was not saved. {episode.error}
          </span>
        )}
      </div>
      <SaveKey episode={episode} onChanged={onChanged} />
    </li>
  )
}

function SaveKey({
  episode,
  onChanged,
}: {
  episode: EpisodeFieldsFragment
  onChanged: () => void
}) {
  const save = useAloud(SaveEpisodeDocument, 'That episode could not be saved.')

  if (save.loading || episode.state === 'saving') {
    return (
      <span className="episode-save" role="status" aria-label="Saving">
        <Loader size={16} color="var(--accent)" />
      </span>
    )
  }

  if (episode.state === 'saved') return null

  const failed = episode.state === 'failed'

  return (
    <button
      type="button"
      className="episode-save"
      title="Save episode"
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
