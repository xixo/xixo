import {
  Alert,
  Button,
  Group,
  Loader,
  Modal,
  NumberInput,
  Select,
  Stack,
  Text,
  Textarea,
} from '@mantine/core'
import { IconPlus, IconSparkles } from '@tabler/icons-react'
import { useEffect, useRef, useState } from 'react'
import {
  DecideProposalDocument,
  type OrganizerFieldsFragment,
  OrganizersDocument,
  ProposalsDocument,
  type ProposalsQuery,
  RemoveOrganizerDocument,
  RunFeedDocument,
  SaveOrganizerDocument,
  UndoProposalDocument,
} from 'xixo'
import { useQuery } from 'xixo/react'
import { ago } from '../when'
import { Failed } from './Failed'
import { useAloud, useSay } from './Say'
import { Sure } from './Sure'

export interface Choice {
  id: string
  key: string
  name?: string | null
  place: string
}

interface Space {
  id: string
  key: string
}

type Organizer = OrganizerFieldsFragment
type Proposal = ProposalsQuery['proposals'][number]

const HOURLY = '3600'

const INTERVALS = [
  { value: HOURLY, label: 'Every hour' },
  { value: '86400', label: 'Every day' },
  { value: '604800', label: 'Every week' },
  { value: '0', label: 'Only when I run it' },
]

const BYTES = [
  { value: String(500 * 1024 * 1024), label: '500 MB' },
  { value: String(2 * 1024 * 1024 * 1024), label: '2 GB' },
  { value: String(10 * 1024 * 1024 * 1024), label: '10 GB' },
  { value: String(100 * 1024 * 1024 * 1024), label: '100 GB' },
]

const LAYOUTS = [
  { value: '', label: 'In the folder it names' },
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
  'Screenshots go under Screenshots by year and month. Statements and invoices go under Finance by year. Also bring in what lands on the Desktop on geiger-m2. Leave anything younger than a week where it is.'

const named = (held: { key: string; name?: string | null }) =>
  held.name || held.key

function every(interval?: number | null) {
  if (!interval) return 'Runs when you run it'

  return (
    INTERVALS.find((held) => held.value === String(interval))?.label ??
    `Every ${Math.round(interval / 60)} minutes`
  )
}

function soon(at: string) {
  const minutes = Math.round((new Date(at).getTime() - Date.now()) / 60000)

  if (minutes <= 0) return 'next run any moment'
  if (minutes < 60) return `next run in ${minutes}m`
  if (minutes < 1440) return `next run in ${Math.round(minutes / 60)}h`

  return `next run in ${Math.round(minutes / 1440)}d`
}

export function Organizers({
  folders,
  models,
  administrator,
  opening,
  onOpened,
}: {
  folders: Choice[]
  models: Choice[]
  administrator: boolean
  opening: Choice | null
  onOpened: () => void
}) {
  const { data, error, loading, refetch } = useQuery(OrganizersDocument)
  const [open, setOpen] = useState<{
    organizer: Organizer | null
    folderId: string | null
    from?: Choice | null
  } | null>(null)
  const organizers = data?.organizers ?? []

  const taken = useRef<Choice | null>(null)

  useEffect(() => {
    if (!opening || !data || taken.current === opening) return

    taken.current = opening
    const writable = folders.some((folder) => folder.id === opening.id)
    const held = organizers.find((each) =>
      writable
        ? each.folder.id === opening.id
        : each.sources.includes(opening.key),
    )
    if (held) setOpen({ organizer: held, folderId: held.folder.id })
    else if (writable) setOpen({ organizer: null, folderId: opening.id })
    else setOpen({ organizer: null, folderId: null, from: opening })
    onOpened()
  }, [opening, data, organizers, folders, onOpened])

  const placeOf = (id: string) =>
    folders.find((folder) => folder.id === id)?.place ?? null

  return (
    <section className="organizers" aria-labelledby="organizers-title">
      <div className="organizers-head">
        <h2 id="organizers-title" className="organizers-title">
          Organizers
        </h2>
        {administrator && (
          <Button
            size="xs"
            variant="default"
            leftSection={<IconPlus size={14} stroke={2} />}
            onClick={() => setOpen({ organizer: null, folderId: null })}
          >
            New organizer
          </Button>
        )}
      </div>

      {error && <Failed error={error} retry={refetch} />}
      {loading && !data && <Loader size="sm" />}

      {data && organizers.length === 0 && (
        <p className="organizers-empty">
          An organizer keeps a folder in order. It runs a prompt you write,
          every hour, and proposes where files belong. Moves it is sure of start
          on their own, and the rest wait for you. Choose Organize… in a
          folder's menu, or New organizer. A read-only folder is copied from,
          and its originals stay where they are.
        </p>
      )}

      {organizers.length > 0 && (
        <ul className="organizer-tiles">
          {organizers.map((organizer) => {
            const place = placeOf(organizer.folder.id)
            return (
              <li key={organizer.id}>
                <button
                  type="button"
                  className="organizer-tile"
                  onClick={() =>
                    setOpen({ organizer, folderId: organizer.folder.id })
                  }
                >
                  <span className="organizer-tile-head">
                    <IconSparkles size={16} stroke={1.8} />
                    <span className="organizer-tile-name">
                      {named(organizer.folder)}
                    </span>
                    {organizer.waiting > 0 && (
                      <span className="organizer-waiting">
                        {organizer.waiting} waiting
                      </span>
                    )}
                  </span>
                  <span className="organizer-tile-prompt">
                    {organizer.prompt}
                  </span>
                  <span className="organizer-tile-facts">
                    {[
                      place ? `on ${place}` : null,
                      organizer.paused
                        ? 'Paused'
                        : organizer.running
                          ? 'Running now'
                          : every(organizer.interval),
                      !organizer.paused &&
                      !organizer.running &&
                      organizer.nextRunAt
                        ? soon(organizer.nextRunAt)
                        : null,
                      `runs on ${organizer.runsOn ? named(organizer.runsOn) : 'the default model server'}`,
                    ]
                      .filter(Boolean)
                      .join(' · ')}
                  </span>
                  {organizer.failure && (
                    <span className="organizer-tile-failure">
                      The last run failed: {organizer.failure}
                    </span>
                  )}
                </button>
              </li>
            )
          })}
        </ul>
      )}

      {open && (
        <OrganizerDialog
          organizer={open.organizer}
          folderId={open.folderId}
          from={open.from ?? null}
          folders={folders}
          models={models}
          administrator={administrator}
          onClose={() => setOpen(null)}
          onSaved={(saved) => {
            setOpen({ organizer: saved, folderId: saved.folder.id })
            refetch()
          }}
          onRemoved={() => {
            setOpen(null)
            refetch()
          }}
        />
      )}
    </section>
  )
}

export function OrganizerDialog({
  organizer,
  folderId,
  from,
  folders,
  models,
  administrator,
  onClose,
  onSaved,
  onRemoved,
}: {
  organizer: Organizer | null
  folderId: string | null
  from: Choice | null
  folders: Choice[]
  models: Choice[]
  administrator: boolean
  onClose: () => void
  onSaved: (organizer: Organizer) => void
  onRemoved: () => void
}) {
  const say = useSay()
  const [folder, setFolder] = useState(folderId ?? '')
  const [prompt, setPrompt] = useState(
    organizer?.prompt ??
      (from ? `Copy in what lands in ${named(from)} on ${from.place}.` : ''),
  )
  const [runsOn, setRunsOn] = useState(organizer?.runsOn?.id ?? '')
  const [interval, setInterval] = useState(
    organizer ? String(organizer.interval ?? 0) : HOURLY,
  )
  const [layout, setLayout] = useState(organizer?.layout ?? '')
  const [moves, setMoves] = useState<number | string>(
    organizer?.movesPerRun ?? 20,
  )
  const kept = String(organizer?.bytesPerRun ?? BYTES[1].value)
  const [bytes, setBytes] = useState(
    BYTES.some((held) => held.value === kept) ? kept : BYTES[1].value,
  )
  const [removing, setRemoving] = useState(false)
  const save = useAloud(
    SaveOrganizerDocument,
    'The organizer could not be saved.',
  )
  const remove = useAloud(
    RemoveOrganizerDocument,
    'The organizer could not be removed.',
  )
  const run = useAloud(RunFeedDocument, 'The organizer could not run.')
  const chosen = folders.find((held) => held.id === folder)
  const title = organizer
    ? `Organize ${named(organizer.folder)}`
    : from
      ? `Organize ${named(from)}`
      : chosen
        ? `Organize ${named(chosen)}`
        : 'New organizer'

  return (
    <Modal opened onClose={onClose} title={title} size="lg">
      <Stack gap="var(--s4)">
        <form
          onSubmit={async (event) => {
            event.preventDefault()
            const answered = await save.execute({
              id: organizer?.id ?? null,
              folderId: organizer ? null : folder,
              prompt: prompt.trim(),
              interval: Number(interval),
              runsOnId: runsOn || null,
              layout,
              movesPerRun: Number(moves) || null,
              bytesPerRun: bytes,
              fromId: organizer ? null : (from?.id ?? null),
            })
            const saved = answered?.saveOrganizer?.organizer
            if (!saved) return

            say({
              text: `${named(saved.folder)} is organized ${every(saved.interval).toLowerCase()}.`,
            })
            onSaved(saved)
          }}
        >
          <Stack gap="var(--s3)">
            {organizer ? (
              <Text size="sm" c="dimmed">
                {[
                  organizer.folder.key,
                  organizer.ranAt
                    ? `last ran ${ago(organizer.ranAt)}`
                    : 'has not run yet',
                  organizer.sources.length > 0
                    ? `brings files in from ${organizer.sources.join(', ')}`
                    : null,
                ]
                  .filter(Boolean)
                  .join(' · ')}
              </Text>
            ) : (
              <Select
                label={from ? 'Copy into' : 'Folder'}
                description={
                  from
                    ? `${named(from)} on ${from.place} is read only. The organizer copies its files into this folder, and the originals stay where they are.`
                    : 'A folder a machine shares writable. The organizer moves files into it and around inside it.'
                }
                placeholder="Choose a folder"
                data={folders.map((held) => ({
                  value: held.id,
                  label: `${named(held)} on ${held.place}`,
                }))}
                value={folder || null}
                onChange={(value) => setFolder(value ?? '')}
                searchable
                allowDeselect={false}
                disabled={!administrator}
                nothingFoundMessage="No writable folder has that name"
              />
            )}
            <Textarea
              label="Prompt"
              description="How this folder is organized, and which other folders it brings files in from. When it is sure a move is what you asked for, the move starts on its own. Anything else waits for you."
              placeholder={EXAMPLE}
              rows={5}
              value={prompt}
              onChange={(event) => setPrompt(event.currentTarget.value)}
              disabled={!administrator}
            />
            <Group gap="var(--s3)" align="flex-start" grow wrap="wrap">
              <Select
                label="Runs on"
                data={[
                  { value: '', label: 'The default model server' },
                  ...models.map((held) => ({
                    value: held.id,
                    label: `${named(held)} on ${held.place}`,
                  })),
                ]}
                value={runsOn}
                onChange={(value) => setRunsOn(value ?? '')}
                allowDeselect={false}
                disabled={!administrator}
              />
              <Select
                label="How often"
                data={INTERVALS}
                value={interval}
                onChange={(value) => setInterval(value ?? HOURLY)}
                allowDeselect={false}
                disabled={!administrator}
              />
            </Group>
            <Group gap="var(--s3)" align="flex-start" grow wrap="wrap">
              <Select
                label="Dated folders"
                description="Adds the file's own date under the folder it names."
                data={LAYOUTS}
                value={layout}
                onChange={(value) => setLayout(value ?? '')}
                allowDeselect={false}
                disabled={!administrator}
              />
              <NumberInput
                label="Moves a run on its own"
                description="Past this, the rest wait for you."
                min={1}
                max={1000}
                value={moves}
                onChange={setMoves}
                disabled={!administrator}
              />
              <Select
                label="Bytes a run on its own"
                description="Past this, the rest wait for you."
                data={BYTES}
                value={bytes}
                onChange={(value) => setBytes(value ?? BYTES[1].value)}
                allowDeselect={false}
                disabled={!administrator}
              />
            </Group>
            {!administrator && (
              <Alert variant="light">
                Only an administrator changes an organizer. You can approve or
                decline what it proposes.
              </Alert>
            )}
            <Group justify="space-between" align="center" wrap="wrap">
              <div>
                {organizer && administrator && (
                  <Button
                    variant="subtle"
                    color="red"
                    onClick={() => setRemoving(true)}
                  >
                    Remove organizer
                  </Button>
                )}
              </div>
              <Group gap="var(--s2)">
                {organizer && (
                  <Button
                    variant="default"
                    loading={run.loading}
                    onClick={async () => {
                      const answered = await run.execute({ id: organizer.id })
                      if (answered) say({ text: 'The organizer is running.' })
                    }}
                  >
                    Run now
                  </Button>
                )}
                {administrator && (
                  <Button
                    type="submit"
                    loading={save.loading}
                    disabled={prompt.trim() === '' || (!organizer && !folder)}
                  >
                    {organizer ? 'Save' : 'Create organizer'}
                  </Button>
                )}
              </Group>
            </Group>
          </Stack>
        </form>

        {organizer && <Queue space={organizer.folder} />}
      </Stack>

      {organizer && (
        <Sure
          opened={removing}
          onClose={() => setRemoving(false)}
          title={`Stop organizing ${named(organizer.folder)}?`}
          verb="Remove organizer"
          loading={remove.loading}
          onSure={async () => {
            const answered = await remove.execute({ id: organizer.id })
            setRemoving(false)
            if (!answered) return

            say({ text: `${named(organizer.folder)} is no longer organized.` })
            onRemoved()
          }}
        >
          The prompt and its runs are deleted, and the moves still waiting for
          you are declined. Files it already moved stay where they are.
        </Sure>
      )}
    </Modal>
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
                {proposal.decidedBy === 'charter' ? ' on its own' : ''}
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
  const copy = proposal.kind === 'copy'

  return (
    <li className="organizer-row" data-kind={proposal.kind}>
      <div className="organizer-main">
        <span className="organizer-file">
          {proposal.feed.title || proposal.feed.key}
          {twin && <span className="organizer-kind">twin</span>}
          {copy && <span className="organizer-kind">copy</span>}
        </span>
        <span className="organizer-path">
          {twin
            ? `remove ${from}, already at ${space.key}/${proposal.twinPath}`
            : `${copy ? 'copy ' : ''}${from} → ${into}`}
        </span>
        <span className="organizer-reason">{proposal.reason}</span>
      </div>
      <div className="organizer-acts">{children}</div>
    </li>
  )
}
