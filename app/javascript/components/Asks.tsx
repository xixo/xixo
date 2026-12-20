import { Button, Group, Loader } from '@mantine/core'
import { IconSparkles } from '@tabler/icons-react'
import { useState } from 'react'
import { Link } from 'react-router-dom'
import { AsksDocument, type RowFragment } from 'xixo'
import { useQuery } from 'xixo/react'
import { usePages } from '../hooks/usePages'
import { useTitle } from '../hooks/useTitle'
import { dated } from '../when'
import { Failed } from './Failed'
import { Line, Nothing, Page, Section } from './Grouped'

const PAGE = 30

export function Asks() {
  useTitle('Asks')

  const [cursor, setCursor] = useState<string | null>(null)
  const { data, loading, error, refetch } = useQuery(AsksDocument, {
    after: cursor,
    limit: PAGE,
  })
  const page = data?.feeds
  const [asks] = usePages<RowFragment>(page, cursor)
  const next = page?.hasMore ? (page.nextCursor ?? null) : null

  return (
    <Page
      title="Asks"
      action={
        <Button component={Link} to="/ask" size="compact-sm" variant="default">
          Ask xixo
        </Button>
      }
    >
      {error ? (
        <Failed error={error} retry={refetch} />
      ) : loading && asks.length === 0 ? (
        <Loader size="sm" color="var(--accent)" />
      ) : asks.length === 0 ? (
        <Nothing icon={IconSparkles} title="No asks yet">
          The questions you ask xixo are kept here with their answers.
        </Nothing>
      ) : (
        <Section label="Asks">
          {asks.map((ask) => (
            <Line
              key={ask.id}
              to={`/items/${ask.id}`}
              name={ask.title ?? ask.key ?? 'Untitled'}
              says={ask.summary}
              value={dated(ask.createdAt)}
            />
          ))}
        </Section>
      )}
      {next !== null && (
        <Group justify="center" p="var(--s2)">
          <Button
            size="compact-sm"
            variant="subtle"
            onClick={() => setCursor(next)}
          >
            Show older asks
          </Button>
        </Group>
      )}
    </Page>
  )
}
