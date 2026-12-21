import { Button, Group, Loader, Stack, Text } from '@mantine/core'
import { useState } from 'react'
import { Link } from 'react-router-dom'
import { ClearPlaysDocument, ListeningDocument } from 'xixo'
import { useMutation, useQuery } from 'xixo/react'
import { Failed } from './Failed'

const SPANS = [7, 30] as const

const plural = (held: number, one: string) =>
  `${held.toLocaleString()} ${held === 1 ? one : `${one}s`}`

export function listened(seconds: number) {
  const minutes = Math.round(seconds / 60)
  if (minutes < 60) return plural(minutes, 'minute')
  return plural(Math.round(minutes / 6) / 10, 'hour')
}

export function Played() {
  const [days, setDays] = useState<number>(7)
  const [sure, setSure] = useState(false)
  const { data, loading, error, refetch } = useQuery(ListeningDocument, {
    days,
  })
  const clear = useMutation(ClearPlaysDocument)
  const heard = data?.listening

  const cleared = async () => {
    setSure(false)
    if (await clear.execute({})) refetch()
  }

  return (
    <Stack gap="var(--s4)" aria-label="What you played">
      <Group gap="var(--s2)">
        {SPANS.map((span) => (
          <button
            key={span}
            type="button"
            className="chip"
            aria-pressed={days === span}
            data-on={days === span}
            onClick={() => setDays(span)}
          >
            {span} days
          </button>
        ))}
      </Group>
      {error && <Failed error={error} retry={refetch} />}
      {clear.error && (
        <Failed error={clear.error} retry={() => setSure(true)} />
      )}
      {loading && !heard && <Loader size="sm" color="var(--accent)" />}
      {heard && (
        <>
          <Text>
            {heard.plays === 0
              ? `You played nothing in the last ${heard.days} days.`
              : `You played ${plural(heard.plays, 'time')} in the last ${heard.days} days, for ${listened(heard.seconds)}.`}{' '}
            {`${plural(heard.added, 'file')} joined the catalog in the same days.`}
          </Text>
          {heard.mostPlayed.length > 0 && (
            <section>
              <h2 className="music-heading">Played most</h2>
              <ol className="played">
                {heard.mostPlayed.map((row) => (
                  <li key={row.feed?.id ?? `episode-${row.episode?.id}`}>
                    {row.feed ? (
                      <Link to={`/items/${row.feed.id}`}>
                        {row.feed.title ?? row.feed.key}
                      </Link>
                    ) : (
                      <span>{row.episode?.title}</span>
                    )}
                    <span className="figure">{plural(row.plays, 'play')}</span>
                  </li>
                ))}
              </ol>
            </section>
          )}
          <Text size="sm" c="dimmed">
            Only you can see what you played. Everyone else sees totals.
          </Text>
          <Group gap="var(--s2)">
            {sure ? (
              <>
                <Button color="red" loading={clear.loading} onClick={cleared}>
                  Clear all my plays
                </Button>
                <Button variant="default" onClick={() => setSure(false)}>
                  Keep them
                </Button>
              </>
            ) : (
              <Button
                variant="default"
                disabled={heard.plays === 0 && heard.mostPlayed.length === 0}
                onClick={() => setSure(true)}
              >
                Clear history
              </Button>
            )}
          </Group>
        </>
      )}
    </Stack>
  )
}
