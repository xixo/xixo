import { ActionIcon, Button, Group, Loader, Stack } from '@mantine/core'
import { IconRefresh } from '@tabler/icons-react'
import { Link, useParams, useSearchParams } from 'react-router-dom'
import {
  CheckMailDocument,
  FromSenderDocument,
  SendersDocument,
  type SendersQuery,
} from 'xixo'
import { useMutation, useQuery } from 'xixo/react'
import { useEndless } from '../hooks/useEndless'
import { useCursor, usePages } from '../hooks/usePages'
import { useTitle } from '../hooks/useTitle'
import { ago } from '../when'
import { lettersOf, Monogram, senderPath } from './EmailRow'
import { Failed } from './Failed'
import { Lost } from './Lost'
import { type Row, Rows } from './Rows'

type Sender = SendersQuery['senders'][number]

const PAGE = 40
const SHELVED = 12
const BY = 'by'
const SENDERS = 'senders'

export function useBySender() {
  const [params] = useSearchParams()

  return params.get(BY) === SENDERS
}

function counted(messages: number) {
  return messages === 1 ? '1 message' : `${messages.toLocaleString()} messages`
}

function Face({ sender, size }: { sender: Sender; size: number }) {
  return (
    <Monogram
      letters={lettersOf(sender.name ?? sender.address)}
      seed={sender.address}
      size={size}
    />
  )
}

export function useSenders(shown: boolean) {
  const held = useQuery(SendersDocument, undefined, { skip: !shown })

  return shown ? (held.data?.senders ?? []) : []
}

export function Mail({ senders }: { senders: Sender[] }) {
  const [params, setParams] = useSearchParams()
  const bySender = useBySender()
  const check = useMutation(CheckMailDocument)

  if (senders.length === 0) return null

  const show = (chosen: boolean) => {
    const next = new URLSearchParams(params)
    if (chosen) next.set(BY, SENDERS)
    else next.delete(BY)
    setParams(next, { replace: true })
  }

  return (
    <>
      {senders.length >= 3 && (
        <section>
          <h2 className="music-heading">People</h2>
          <div className="people">
            {senders.slice(0, SHELVED).map((sender) => (
              <Link
                key={sender.address}
                to={senderPath(sender.address)}
                className="person"
                title={counted(sender.messages)}
              >
                <Face sender={sender} size={64} />
                <span>{sender.name ?? sender.address}</span>
              </Link>
            ))}
          </div>
        </section>
      )}

      <div className="music-sort">
        <button
          type="button"
          className="chip"
          aria-pressed={!bySender}
          data-on={!bySender}
          onClick={() => show(false)}
        >
          Inbox
        </button>
        <button
          type="button"
          className="chip"
          aria-pressed={bySender}
          data-on={bySender}
          onClick={() => show(true)}
        >
          Senders
        </button>
        <ActionIcon
          variant="subtle"
          color="gray"
          radius="xl"
          aria-label="Check for new email"
          title="Check for new email"
          loading={check.loading}
          onClick={() => check.execute({})}
        >
          <IconRefresh size={18} aria-hidden />
        </ActionIcon>
      </div>

      {bySender && (
        <div className="artists">
          {senders.map((sender) => (
            <Link
              key={sender.address}
              to={senderPath(sender.address)}
              className="artist"
            >
              <Face sender={sender} size={44} />
              <span className="song-names">
                <span className="song-title">
                  {sender.name ?? sender.address}
                </span>
                {sender.name && (
                  <span className="song-by">{sender.address}</span>
                )}
              </span>
              <span className="sender-facts">
                <strong>{sender.messages.toLocaleString()}</strong>
                <time dateTime={sender.latestAt}>{ago(sender.latestAt)}</time>
              </span>
            </Link>
          ))}
        </div>
      )}
    </>
  )
}

export function SenderPage() {
  const { address = '' } = useParams()

  return <SenderMail key={address} address={address} />
}

function SenderMail({ address }: { address: string }) {
  const [cursor, setCursor] = useCursor(address)
  const held = useQuery(FromSenderDocument, {
    sender: address,
    after: cursor,
    limit: PAGE,
  })
  const page = held.data?.feeds
  const [rows] = usePages<Row>(page, cursor, address)
  const next = page?.hasMore ? (page.nextCursor ?? null) : null
  const edge = useEndless(
    () => setCursor(next),
    next !== null && !held.loading && !held.error,
  )
  const name =
    rows.find((row) => row.email?.sender && row.email.sender !== address)?.email
      ?.sender ?? null

  useTitle(name ?? address)

  if (held.error) return <Failed error={held.error} retry={held.refetch} />
  if (!page) return <Loader size="sm" color="var(--accent)" />
  if (page.total === 0) return <Lost />

  return (
    <Stack gap="var(--s5)">
      <header className="show-head sender-head">
        <Monogram
          letters={lettersOf(name ?? address)}
          seed={address}
          size={96}
        />
        <h1>{name ?? address}</h1>
        {name && <p className="sender-address">{address}</p>}
        <p className="sender-count">{counted(page.total ?? rows.length)}</p>
      </header>

      <Rows rows={rows} view="list" days sent />

      {next !== null && (
        <Group justify="center" ref={edge}>
          <Button
            variant="default"
            onClick={() => setCursor(next)}
            loading={held.loading}
          >
            Load more
          </Button>
        </Group>
      )}
    </Stack>
  )
}
