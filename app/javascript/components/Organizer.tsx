import {
  Alert,
  Button,
  Group,
  Loader,
  Modal,
  NumberInput,
  SegmentedControl,
  Select,
  Stack,
  Text,
  Textarea,
} from '@mantine/core'
import { useEffect, useState } from 'react'
import {
  DecideProposalDocument,
  FeedScheduleDocument,
  ProposalsDocument,
  type ProposalsQuery,
  RunFeedDocument,
  SaveFeedDocument,
  UndoProposalDocument,
} from 'xixo'
import { useMutation, useQuery } from 'xixo/react'
import { ago } from '../when'
import { Failed } from './Failed'
import { useAloud } from './Say'

export interface Space {
  id: string
  key: string
  name?: string | null
  charter?: { id: string; key: string } | null
}

type Proposal = ProposalsQuery['proposals'][number]

const INTERVALS = [
  { value: '0', label: 'Only when run by hand' },
  { value: '3600', label: 'Every hour' },
  { value: '86400', label: 'Every day' },
  { value: '604800', label: 'Every week' },
]

const BYTES = [
  { value: String(500 * 1024 * 1024), label: '500 MB' },
  { value: String(2 * 1024 * 1024 * 1024), label: '2 GB' },
  { value: String(10 * 1024 * 1024 * 1024), label: '10 GB' },
  { value: String(100 * 1024 * 1024 * 1024), label: '100 GB' },
]

const LAYOUTS = [
  { value: '', label: 'In the folder itself' },
  { value: 'year', label: 'By year' },
  { value: 'month', label: 'By year and month' },
  { value: 'day', label: 'By year, month, and day' },
]

const STATUS: Record<string, string> = {
  proposed: 'waiting for you',
  approved: 'approved',
  declined: 'declined',
  moving: 'moving',
  done: 'moved',
  failed: 'did not move',
  returning: 'going back',
  returned: 'back where it was',
}

const EXAMPLE =
  'Look through the Desktop on the Mac. Screenshots go under Screenshots by year and month. Statements and invoices go under Finance by year. Leave anything younger than a week where it is.'

export function Organizer({
  space,
  administrator,
  onClose,
  onChanged,
}: {
  space: Space | null
  administrator: boolean
  onClose: () => void
  onChanged: () => void
}) {
  return (
    <Modal
      opened={space !== null}
      onClose={onClose}
      title={space ? `Organize ${space.name || space.key}` : ''}
      size="lg"
    >
      {space && (
        <Stack gap="var(--s4)">
          <Text size="sm" c="dimmed">
            This folder is xixo's space on its machine. A charter says how it is
            organized. Each run proposes moves into it, or the removal of a copy
            the space already holds, and nothing moves until you approve it
            here.
          </Text>
          <Charter
            space={space}
            administrator={administrator}
            onChanged={onChanged}
          />
          <Queue space={space} />
        </Stack>
      )}
    </Modal>
  )
}

function Charter({
  space,
  administrator,
  onChanged,
}: {
  space: Space
  administrator: boolean
  onChanged: () => void
}) {
  const [written, setWritten] = useState(space.charter ?? null)
  const key = written?.key ?? ''
  const { data, loading, refetch } = useQuery(
    FeedScheduleDocument,
    { key },
    { skip: key === '' },
  )
  const held = data?.feed
  const [prompt, setPrompt] = useState('')
  const [interval, setInterval] = useState('0')
  const [mode, setMode] = useState<'propose' | 'organize'>('propose')
  const [moves, setMoves] = useState<number | string>(20)
  const [bytes, setBytes] = useState(BYTES[1].value)
  const [layout, setLayout] = useState('')
  const save = useAloud(SaveFeedDocument, 'The charter could not be saved.')
  const run = useAloud(RunFeedDocument, 'The charter could not be run.')

  useEffect(() => {
    setPrompt(held?.schedule?.prompt ?? '')
    setInterval(String(held?.schedule?.interval ?? 0))
    setMode(held?.schedule?.organizes ? 'organize' : 'propose')
    setMoves(held?.schedule?.movesPerRun ?? 20)
    const kept = String(held?.schedule?.bytesPerRun ?? BYTES[1].value)
    setBytes(BYTES.some((held) => held.value === kept) ? kept : BYTES[1].value)
    setLayout(held?.schedule?.layout ?? '')
  }, [held])

  if (key !== '' && loading && !held) return <Loader size="sm" />

  return (
    <form
      className="organizer-charter"
      onSubmit={async (event) => {
        event.preventDefault()
        const answered = await save.execute({
          id: held?.id ?? written?.id ?? null,
          spaceId: space.id,
          prompt: prompt.trim(),
          interval: Number(interval),
          organizes: mode === 'organize',
          movesPerRun: Number(moves) || null,
          bytesPerRun: bytes,
          layout,
        })
        const saved = answered?.saveFeed?.feed
        if (saved) {
          setWritten({ id: saved.id, key: saved.key })
          if (key !== '') refetch()
          onChanged()
        }
      }}
    >
      <Stack gap="var(--s3)">
        <Textarea
          label="Charter"
          description="How this space is organized, and which folders it draws from, in your own words."
          placeholder={EXAMPLE}
          rows={4}
          value={prompt}
          onChange={(event) => setPrompt(event.currentTarget.value)}
          disabled={!administrator}
        />
        <Stack gap="var(--s2)">
          <Text size="sm" fw={600}>
            What it may do
          </Text>
          <SegmentedControl
            data={[
              { value: 'propose', label: 'Propose, and I approve' },
              { value: 'organize', label: 'Organize on its own' },
            ]}
            value={mode}
            onChange={(value) => setMode(value as 'propose' | 'organize')}
            disabled={!administrator}
          />
          {mode === 'organize' && (
            <Group gap="var(--s3)" align="flex-end" wrap="wrap">
              <NumberInput
                label="Moves a run"
                description="Past this, the rest wait for you."
                min={1}
                max={1000}
                value={moves}
                onChange={setMoves}
                disabled={!administrator}
                w={160}
              />
              <Select
                label="Bytes a run"
                data={BYTES}
                value={bytes}
                onChange={(value) => setBytes(value ?? BYTES[1].value)}
                allowDeselect={false}
                disabled={!administrator}
                w={140}
              />
            </Group>
          )}
        </Stack>
        <Group gap="var(--s3)" align="flex-end" wrap="wrap">
          <Select
            label="Layout"
            description="Where a file lands under the folder the charter names, by the file's own date."
            data={LAYOUTS}
            value={layout}
            onChange={(value) => setLayout(value ?? '')}
            allowDeselect={false}
            disabled={!administrator}
            w={240}
          />
          <Select
            label="Runs"
            data={INTERVALS}
            value={interval}
            onChange={(value) => setInterval(value ?? '0')}
            allowDeselect={false}
            disabled={!administrator}
            w={220}
          />
        </Group>
        <Group justify="flex-end" align="flex-end" wrap="wrap">
          <Group gap="var(--s2)">
            {held && (
              <Button
                variant="default"
                loading={run.loading}
                onClick={async () => {
                  const answered = await run.execute({ id: held.id })
                  if (answered) onChanged()
                }}
              >
                Run now
              </Button>
            )}
            {administrator && (
              <Button
                type="submit"
                loading={save.loading}
                disabled={prompt.trim() === ''}
              >
                {held ? 'Save charter' : 'Write charter'}
              </Button>
            )}
          </Group>
        </Group>
        {held?.schedule?.sources && held.schedule.sources.length > 0 && (
          <Text size="sm" c="dimmed">
            Draws from {held.schedule.sources.join(', ')}. A file that arrives
            there is put to the charter within minutes.
          </Text>
        )}
        {!administrator && (
          <Alert variant="light">
            Only an administrator writes a charter. You can approve or decline
            what it proposes.
          </Alert>
        )}
      </Stack>
    </form>
  )
}

function Queue({ space }: { space: Space }) {
  const { data, error, loading, refetch } = useQuery(ProposalsDocument, {
    spaceId: space.id,
  })
  const decide = useAloud(DecideProposalDocument, 'That could not be decided.')
  const undo = useAloud(UndoProposalDocument, 'That could not go back.')
  const [deciding, setDeciding] = useState<string | null>(null)
  const proposals = data?.proposals ?? []
  const open = proposals.filter((held) => held.status === 'proposed')
  const decided = proposals.filter((held) => held.status !== 'proposed')

  if (error) return <Failed error={error} retry={refetch} />
  if (loading && !data) return <Loader size="sm" />

  const settle = async (proposal: Proposal, approve: boolean) => {
    setDeciding(proposal.id)
    await decide.execute({ id: proposal.id, approve })
    setDeciding(null)
    refetch()
  }

  return (
    <section className="organizer-queue" aria-label="Proposed moves">
      <h3 className="organizer-title">
        {open.length === 0
          ? 'Nothing is waiting for you'
          : `${open.length} ${open.length === 1 ? 'move waits' : 'moves wait'} for you`}
      </h3>
      {open.length > 1 && (
        <Group gap="var(--s2)">
          <Button
            size="xs"
            loading={deciding === 'all'}
            onClick={async () => {
              setDeciding('all')
              for (const proposal of open) {
                await decide.execute({ id: proposal.id, approve: true })
              }
              setDeciding(null)
              refetch()
            }}
          >
            Approve all {open.length}
          </Button>
        </Group>
      )}
      <ul className="organizer-list">
        {open.map((proposal) => (
          <Row key={proposal.id} proposal={proposal} space={space}>
            <Group gap="var(--s2)">
              <Button
                size="xs"
                loading={deciding === proposal.id}
                onClick={() => settle(proposal, true)}
              >
                Approve
              </Button>
              <Button
                size="xs"
                variant="default"
                disabled={deciding !== null}
                onClick={() => settle(proposal, false)}
              >
                Decline
              </Button>
            </Group>
          </Row>
        ))}
        {decided.map((proposal) => (
          <Row key={proposal.id} proposal={proposal} space={space}>
            <Group gap="var(--s2)" wrap="nowrap">
              <span className="organizer-status" data-status={proposal.status}>
                {STATUS[proposal.status] ?? proposal.status}
                {proposal.decidedBy === 'charter' ? ' by the charter' : ''}
                {proposal.decidedAt ? ` · ${ago(proposal.decidedAt)}` : ''}
                {proposal.undoError
                  ? `. It did not go back: ${proposal.undoError}`
                  : ''}
              </span>
              {proposal.undoable && (
                <Button
                  size="xs"
                  variant="default"
                  loading={deciding === `undo-${proposal.id}`}
                  disabled={deciding !== null}
                  title={
                    proposal.undoUntil
                      ? `Sends it back to where it came from. Until ${new Date(proposal.undoUntil).toLocaleDateString()}.`
                      : undefined
                  }
                  onClick={async () => {
                    setDeciding(`undo-${proposal.id}`)
                    await undo.execute({ id: proposal.id })
                    setDeciding(null)
                    refetch()
                  }}
                >
                  Undo
                </Button>
              )}
            </Group>
          </Row>
        ))}
      </ul>
    </section>
  )
}

function Row({
  proposal,
  space,
  children,
}: {
  proposal: Proposal
  space: Space
  children: React.ReactNode
}) {
  const from = [proposal.fromKey, proposal.fromPath].filter(Boolean).join(':')
  const into = proposal.into ? `${space.key}/${proposal.into}` : space.key
  const twin = proposal.kind === 'remove'

  return (
    <li className="organizer-row" data-kind={proposal.kind}>
      <div className="organizer-main">
        <span className="organizer-file">
          {proposal.feed.title || proposal.feed.key}
          {twin && <span className="organizer-kind">twin</span>}
        </span>
        <span className="organizer-path">
          {twin
            ? `remove ${from}, already at ${space.key}/${proposal.twinPath}`
            : `${from} → ${into}`}
        </span>
        <span className="organizer-reason">{proposal.reason}</span>
      </div>
      <div className="organizer-acts">{children}</div>
    </li>
  )
}
