import { Button } from '@mantine/core'
import { useDebouncedValue } from '@mantine/hooks'
import { IconFileImport, IconMicrophone } from '@tabler/icons-react'
import { useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import {
  ImportPodcastsDocument,
  SaidInEpisodesDocument,
  UpNextDocument,
  type UpNextFieldsFragment,
} from 'xixo'
import { useQuery } from 'xixo/react'
import { clock } from '../music'
import { listened, playableEpisode } from '../podcasts'
import { toldThisWeek } from '../skips'
import { dated } from '../when'
import { Art, usePlayer } from './Player'
import { PlayKey } from './PlayKey'
import { useAloud, useSay } from './Say'

const SHORT = 4

export function UpNext() {
  const { kept } = usePlayer()
  const { data, refetch } = useQuery(UpNextDocument)
  const [all, setAll] = useState(false)
  const [catching, setCatching] = useState(false)
  const episodes = data?.upNext ?? []
  const told = toldThisWeek(episodes)

  useEffect(() => {
    if (kept > 0) refetch()
  }, [kept, refetch])

  if (episodes.length === 0) return null

  const shown = catching ? told : all ? episodes : episodes.slice(0, SHORT)

  return (
    <section>
      <div className="up-next-head">
        <h2 className="music-heading">
          {catching ? 'This week, in short' : 'Up next'}
        </h2>
        {told.length > 0 && (
          <button
            type="button"
            className="chip"
            data-on={catching}
            aria-pressed={catching}
            onClick={() => setCatching(!catching)}
          >
            Catch me up
          </button>
        )}
        {!catching && episodes.length > SHORT && (
          <button
            type="button"
            className="chip"
            aria-expanded={all}
            onClick={() => setAll(!all)}
          >
            {all ? 'Show less' : 'See all'}
          </button>
        )}
      </div>
      <ol className="episodes">
        {shown.map((episode) => (
          <Coming key={episode.id} episode={episode} gist={catching} />
        ))}
      </ol>
    </section>
  )
}

function Coming({
  episode,
  gist,
}: {
  episode: UpNextFieldsFragment
  gist: boolean
}) {
  const show = episode.podcast
  const about = [
    show.title,
    episode.publishedAt && dated(episode.publishedAt),
    listened(episode),
  ]

  return (
    <li className="coming">
      <Art url={show.artUrl ?? null} size={56} blank={IconMicrophone} />
      <Link className="episode-open" to={`/podcasts/${show.id}/${episode.id}`}>
        <span className="episode-title">{episode.title}</span>
        <span className="song-by">{about.filter(Boolean).join(' · ')}</span>
        {gist && <span className="episode-gist">{episode.gist}</span>}
      </Link>
      <PlayKey episode={episode} show={show} />
    </li>
  )
}

export function Said({ term }: { term: string }) {
  const { playFrom } = usePlayer()
  const [settled] = useDebouncedValue(term, 400)
  const { data } = useQuery(
    SaidInEpisodesDocument,
    { term: settled },
    { skip: !settled },
  )
  const said = settled === term ? (data?.saidInEpisodes ?? []) : []
  if (said.length === 0) return null

  return (
    <section>
      <h2 className="music-heading">Said in episodes</h2>
      <ol className="moments">
        {said.map((moment) => (
          <li key={moment.id}>
            <button
              type="button"
              onClick={() =>
                playFrom(
                  playableEpisode(moment.episode, moment.episode.podcast),
                  moment.at,
                )
              }
            >
              <span className="figure">{clock(moment.at)}</span>
              <span>
                {moment.words}
                <span className="song-by">
                  {moment.episode.title} · {moment.episode.podcast.title}
                </span>
              </span>
            </button>
          </li>
        ))}
      </ol>
    </section>
  )
}

export function ImportShows({ onDone }: { onDone: () => void }) {
  const say = useSay()
  const input = useRef<HTMLInputElement>(null)
  const bring = useAloud(
    ImportPodcastsDocument,
    'Those shows could not be imported.',
  )

  const read = async (file: File) => {
    const answer = await bring.execute({ opml: await file.text() })
    const count = answer?.importPodcasts?.count
    if (count === undefined) return

    say({
      text:
        count === 0
          ? 'You already follow every show in that file.'
          : `xixo now follows ${count} more ${count === 1 ? 'show' : 'shows'}.`,
    })
    onDone()
  }

  return (
    <>
      <input
        ref={input}
        type="file"
        accept=".opml,.xml"
        hidden
        aria-label="File of shows"
        onChange={(event) => {
          const file = event.currentTarget.files?.[0]
          event.currentTarget.value = ''
          if (file) read(file)
        }}
      />
      <Button
        variant="default"
        leftSection={<IconFileImport size={18} />}
        loading={bring.loading}
        onClick={() => input.current?.click()}
      >
        Import shows
      </Button>
    </>
  )
}
