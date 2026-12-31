import {
  Alert,
  Button,
  CopyButton,
  Loader,
  Modal,
  NumberInput,
  Popover,
  Switch,
} from '@mantine/core'
import {
  IconClock,
  IconFolder,
  IconInfoCircle,
  IconPlus,
  IconServer,
} from '@tabler/icons-react'
import { type ReactNode, useEffect, useState } from 'react'
import { useNavigate, useParams, useSearchParams } from 'react-router-dom'
import {
  ArchiveResourceDocument,
  CheckResourceDocument,
  DeleteResourceDocument,
  LinkUpdatesDocument,
  RequestMachineUpdateDocument,
  ResourcesDocument,
  SetDefaultInferenceDocument,
  SetDefaultLargeFilesDocument,
  SetDefaultStorageDocument,
  SetFolderForEveryoneDocument,
  SetFolderWritableDocument,
  SetMachinePlanDocument,
  SetSyncIntervalDocument,
  SetupDocument,
  SyncResourceDocument,
} from 'xixo'
import { useQuery } from 'xixo/react'
import { session } from '../hooks/useSession'
import { useTitle } from '../hooks/useTitle'
import {
  cannotRead,
  disks,
  humane,
  lastSeen,
  memory,
  reads,
  sized,
  stored,
  typeName,
  unanswered,
  upFor,
  type Waiting,
  waitingForAny,
  waitingOn,
  warning,
} from '../plain'
import { unraised } from '../shared'
import { ago, dated } from '../when'
import { AddTo, type Form, type Place, SERVERS } from './AddTo'
import { Attach } from './Attach'
import { type Editing, glyphFor } from './attaching'
import { BuiltIn, type BuiltInTool } from './BuiltIn'
import { Failed } from './Failed'
import { Line, Page, Section } from './Grouped'
import {
  AskingLine,
  type Gpu,
  LinkUpDialog,
  type LinkUpInfo,
  type PlanLine,
  useLinkRequests,
} from './LinkUp'
import { MachineIcon } from './MachineIcon'
import { Move, type Moving } from './Move'
import { type Choice, Organizers } from './Organizer'
import { RunsDialog } from './Runs'
import { useAloud, useSay } from './Say'
import { Sure } from './Sure'
import {
  canGoFirst,
  canUpdateNow,
  Fleet,
  type LinkUpdates,
  type Rollout,
  rollbackSaid,
  ServerBuild,
  steerable,
  updateFact,
} from './Updating'

interface Resource {
  id: string
  type: string
  key: string
  name?: string | null
  healthy: boolean
  checking: boolean
  checkedAt?: string | null
  checkError?: string | null
  sight?: string | null
  offline: boolean
  offlineHost?: string | null
  offlineLastSeenAt?: string | null
  emptiedAt?: string | null
  syncing: boolean
  syncable: boolean
  defaultStorage: boolean
  defaultInference: boolean
  defaultLargeFiles: boolean
  itemsCount: number
  capabilities: string[]
  syncInterval?: number | null
  syncedAt?: string | null
  nextSyncAt?: string | null
  archivedAt?: string | null
  settings: Record<string, unknown>
  heldCredentials: string[]
  changeable: boolean
  manageable: boolean
  locked?: boolean
  byteLimit?: string | number | null
  usedBytes?: string | number | null
  personal: boolean
  forOperators: boolean
  delegated: boolean
  needsConnect: boolean
  movable?: boolean
  space?: boolean
  spacePossible?: boolean
  copyable?: boolean
  charter?: { id: string; key: string } | null
  connectedBy?: string | null
  connectUrl?: string | null
  cloneUrl?: string | null
  via?: string | null
  machineId?: string | null
  machine?: {
    hostname?: string | null
    version?: string | null
    release?: string | null
    current?: boolean | null
    updates: boolean
    updatesItself: boolean
    updateState: string
    lastUpdatedAt?: string | null
    lastRollback?: string | null
    lastRollbackAt?: string | null
    connected: boolean
    seenAt?: string | null
    uptime?: number | null
    carried?: number | string | null
    folders: string[]
    spaces?: string[]
    extractors: string[]
    unread: string[]
    writable: string[]
    heldBack: string[]
    lends: boolean
    tools: string[]
    warnings: string[]
    os?: string | null
    system?: string | null
    model?: string | null
    kind?: string | null
    arch?: string | null
    battery?: boolean
    gpus: Gpu[]
    plan: PlanLine[]
    waiting: Waiting[]
    linked: boolean
    hostsGit: boolean
    services: {
      kind: string
      port: number
    }[]
    parts: Part[]
    memoryTotal?: number | string | null
    memoryAvailable?: number | string | null
    disks: {
      path: string
      total?: number | string | null
      free?: number | string | null
    }[]
  } | null
}

interface Group {
  machine: Resource | null
  place: Place
  rows: Resource[]
}

type Mode = 'read' | 'write' | 'space'

const MODES: Record<Mode, string> = {
  read: 'Read only',
  write: 'Read and write',
  space: 'Organized',
}

function sharedAs(folders: string[], rows: Resource[]) {
  return folders.map((folder) => ({
    folder,
    held: rows.filter(
      (resource) =>
        resource.type === 'filesystem' &&
        `${resource.settings.folder ?? ''}` === folder,
    ),
  }))
}

const MACHINE = 'machine'
const LOCAL = 'local'
const REPOSITORY = 'repository'
function reachable(resource: Resource) {
  if (!resource.machine?.connected) return 0
  return resource.key === LOCAL ? 2 : 1
}

const THIS_SERVER = 'xixo server'

const CHECKING_POLL = 2000

function told(resource: Resource) {
  if (resource.offline) {
    const host = resource.offlineHost ?? 'its machine'

    return resource.offlineLastSeenAt
      ? `${host} was last seen ${ago(resource.offlineLastSeenAt)}`
      : `${host} has not been seen on ${resource.via ?? 'its network'}`
  }

  if (resource.checkError) return humane(resource.checkError)

  return resource.checkedAt
    ? `checked ${ago(resource.checkedAt)}`
    : 'not checked yet'
}

function plural(count: number, one: string, many = `${one}s`) {
  return `${count.toLocaleString()} ${count === 1 ? one : many}`
}

function named(resource: Resource) {
  return resource.name || resource.key
}

interface Part {
  name: string
  version?: string | null
  state: string
  port?: number | null
  warning?: string | null
  pulls: {
    model: string
    done: number | string
    total: number | string
    ready: boolean
    error?: string | null
  }[]
}

const PART_SAYS: Record<string, string> = {
  missing: 'has not started',
  fetching: 'is being downloaded',
  starting: 'is starting',
  running: 'is running',
  failed: 'failed',
  stopped: 'is stopped',
}

export function partSaid(part: Part) {
  const named = part.name === 'models' ? 'Ollama' : part.name
  const said = `${named}${part.version ? ` ${part.version}` : ''} ${PART_SAYS[part.state] ?? part.state}`
  const pulling = part.pulls.find((pull) => !pull.ready && !pull.error)
  if (part.state === 'running' && pulling) {
    const total = Number(pulling.total)
    const percent =
      total > 0 ? Math.floor((Number(pulling.done) / total) * 100) : 0
    return `${said}, pulling ${pulling.model}${total > 0 ? ` ${percent}%` : ''}`
  }

  const failed = part.pulls.find((pull) => pull.error)
  if (part.state === 'running' && failed)
    return `${said}, and ${failed.model} could not be pulled`

  return part.warning ? `${said}: ${part.warning}` : said
}

function facts(
  machine: NonNullable<Resource['machine']>,
  release?: string | null,
) {
  if (!machine.linked && !machine.connected && !machine.seenAt) return []

  return [
    reads(machine.extractors, machine.unread),
    ...machine.parts.map(partSaid),
    heldBack(machine.heldBack),
    waitingOn(machine.waiting, machine.connected),
    updateFact(machine, release ?? machine.release),
  ].filter((line): line is string => Boolean(line))
}

const HELD_BACK: Record<string, string> = {
  lend: 'whole files',
}

function heldBack(held: string[]) {
  if (held.length === 0) return null

  return `Its own config holds back ${held.map((name) => HELD_BACK[name] ?? name).join(', ')}`
}

function placeOf(machine: Resource | null): Place {
  if (!machine)
    return {
      id: null,
      key: LOCAL,
      name: THIS_SERVER,
      host: 'localhost',
      local: true,
      folders: [],
      services: [],
      git: false,
    }

  return {
    id: machine.id,
    key: machine.key,
    name: machine.key === LOCAL ? THIS_SERVER : named(machine),
    host: machine.machine?.hostname || machine.key,
    local: machine.key === LOCAL,
    folders: machine.machine?.folders ?? [],
    services: machine.machine?.services ?? [],
    git: machine.machine?.hostsGit ?? false,
  }
}

function grouped(resources: Resource[]): Group[] {
  const machines = resources
    .filter((resource) => resource.type === MACHINE)
    .sort(
      (a, b) =>
        Number(b.key === LOCAL) - Number(a.key === LOCAL) ||
        Number(Boolean(b.machine?.connected)) -
          Number(Boolean(a.machine?.connected)) ||
        a.key.localeCompare(b.key),
    )
  const local = machines.find((machine) => machine.key === LOCAL) ?? null
  const known = new Set(machines.map((machine) => machine.id))
  const others = resources.filter((resource) => resource.type !== MACHINE)
  const homeless = others.filter(
    (resource) => !resource.machineId || !known.has(resource.machineId),
  )
  const groups = machines.map((machine) => ({
    machine,
    place: placeOf(machine),
    rows: others.filter((resource) => resource.machineId === machine.id),
  }))

  if (local) {
    groups[0].rows.push(...homeless)
    return groups
  }

  return [{ machine: null, place: placeOf(null), rows: homeless }, ...groups]
}

function placed(rows: Resource[]) {
  const rank = (resource: Resource) =>
    resource.capabilities.includes('storage')
      ? 0
      : resource.capabilities.includes('inference')
        ? 1
        : resource.capabilities.includes('transport')
          ? 3
          : 2

  return [...rows].sort(
    (a, b) => rank(a) - rank(b) || a.key.localeCompare(b.key),
  )
}

function titled(resource: Resource, group: Group) {
  const name = named(resource)
  const ending = ` on ${group.place.name}`

  return name.toLowerCase().endsWith(ending.toLowerCase())
    ? name.slice(0, -ending.length)
    : name
}

function troubled(resource: Resource) {
  const machine = resource.machine

  if (resource.archivedAt) return null
  if (resource.needsConnect) return 'Needs connecting'
  if (resource.offline)
    return resource.offlineHost
      ? `${resource.offlineHost} is offline`
      : 'Offline'
  if (machine && !machine.connected)
    return machine.linked || resource.key === LOCAL
      ? ['Not connected', lastSeen(machine)].filter(Boolean).join(' · ')
      : 'Not linked'

  return resource.checkError ? humane(resource.checkError) : null
}

function stated(resource: Resource) {
  const machine = resource.machine

  if (resource.archivedAt) return 'Archived'

  const trouble = troubled(resource)

  if (trouble) return trouble
  if (resource.syncing) return 'Syncing now'
  if (resource.checking) return 'Checking now'
  if (machine)
    return [
      'Connected',
      machine.version ? `xixo link ${machine.version}` : null,
      machine.current === false ? 'update waiting' : null,
    ]
      .filter(Boolean)
      .join(' · ')
  if (
    !resource.capabilities.includes('storage') &&
    !resource.syncable &&
    resource.itemsCount === 0
  )
    return 'Ready'

  return [
    plural(resource.itemsCount, 'item'),
    resource.syncedAt
      ? `synced ${ago(resource.syncedAt)}`
      : resource.syncable
        ? 'not synced yet'
        : null,
  ]
    .filter(Boolean)
    .join(' · ')
}

function shares(machine: Resource | null, resource: Resource) {
  return Boolean(
    machine &&
      !machine.archivedAt &&
      resource.type === 'filesystem' &&
      machine.machine?.folders.includes(`${resource.settings.folder ?? ''}`),
  )
}

export function removalNote(resource: { type: string }) {
  if (resource.type === MACHINE)
    return 'xixo link on it stops, and the folders it shares leave xixo. Nothing on the machine is deleted.'
  if (resource.type === REPOSITORY)
    return 'The repository and its files are deleted. Clone it first to keep a copy. This cannot be undone.'
  if (resource.type === 'database')
    return 'Its files live in xixo and are deleted with it. This cannot be undone.'

  return 'Items found only here leave xixo. The files themselves are not touched.'
}

function attention(group: Group) {
  const { machine: resource } = group
  const machine = resource?.machine
  const away = Boolean(machine?.linked && !machine.connected)
  const problem =
    resource?.checkError && !resource.checking && !away
      ? humane(resource.checkError)
      : null

  return [
    problem,
    machine ? rollbackSaid(machine) : null,
    machine ? warning(machine) : null,
    ...(machine?.warnings ?? []),
  ].filter((line): line is string => Boolean(line))
}

export function Resources() {
  useTitle('Resources')

  const { id: landed } = useParams()
  const navigate = useNavigate()
  const [opened, setOpened] = useState<{
    key: string | null
    landed?: string
  } | null>(null)
  const [connectError, setConnectError] = useState(() =>
    new URLSearchParams(window.location.search).get('connect_error'),
  )
  const say = useSay()
  const [shelved, setShelved] = useState(false)
  const { data, loading, error, refetch } = useQuery(ResourcesDocument, {
    archived: false,
  })
  const shelf = useQuery(
    ResourcesDocument,
    { archived: true },
    { skip: !shelved },
  )
  const sync = useAloud(SyncResourceDocument, 'That resource could not sync.')
  const check = useAloud(
    CheckResourceDocument,
    'That resource could not be checked.',
  )
  const takeDrops = useAloud(
    SetDefaultStorageDocument,
    'That could not take drops.',
  )
  const takeQuestions = useAloud(
    SetDefaultInferenceDocument,
    'That could not take questions.',
  )
  const takeBig = useAloud(
    SetDefaultLargeFilesDocument,
    'That could not take big files.',
  )
  const setInterval = useAloud(
    SetSyncIntervalDocument,
    'That schedule could not be set.',
  )
  const archive = useAloud(
    ArchiveResourceDocument,
    'That resource could not be archived.',
  )
  const audience = useAloud(
    SetFolderForEveryoneDocument,
    'Who sees that folder could not be changed.',
  )
  const sharing = useAloud(
    SetFolderWritableDocument,
    'The machine could not be asked to change what it shares.',
  )

  const [putting, setPutting] = useState<string | null>(null)
  const remove = useAloud(
    DeleteResourceDocument,
    'That resource could not be removed.',
  )
  const [removing, setRemoving] = useState<Resource | null>(null)

  const deleteIt = async (resource: Resource) => {
    const answered = await remove.execute({ id: resource.id })

    if (!answered) return

    setRemoving(null)
    closeResource()
    say({ text: `${named(resource)} is removed.` })
    refetch()
    if (shelved) shelf.refetch()
    builtIn.refetch()
  }

  const putAway = async (resource: Resource, archived: boolean) => {
    setPutting(resource.id)

    const answered = await archive
      .execute({ id: resource.id, archived })
      .finally(() => setPutting(null))

    if (!answered) return

    say({
      text: archived
        ? `${named(resource)} is archived.`
        : `${named(resource)} is back in use.`,
    })
    closeResource()
    refetch()
    if (shelved) shelf.refetch()
    builtIn.refetch()
  }
  const [params, setParams] = useSearchParams()
  const [addingAt, setAdding] = useState<string | null>(null)
  const adding = addingAt ?? (params.has('attach') ? LOCAL : null)
  const builtIn = useQuery(SetupDocument)
  const [form, setForm] = useState<Form | null>(null)
  const [editing, setEditing] = useState<Editing | null>(null)
  const [linkingUp, setLinkingUp] = useState(false)
  const closeResource = () => {
    setOpened({ key: null, landed })
    if (landed) navigate('/settings/resources', { replace: true })
  }
  const [history, setHistory] = useState<Resource | null>(null)
  const [moving, setMoving] = useState<Moving | null>(null)
  const [organizing, setOrganizing] = useState<Resource | null>(null)
  const steering = useAloud(
    RequestMachineUpdateDocument,
    'xixo could not steer that update.',
  )
  const [backing, setBacking] = useState<Resource | null>(null)
  const updating = useQuery(LinkUpdatesDocument)
  const linked = (updating.data?.linkUpdates ?? null) as LinkUpdates | null

  const checking = (data?.resources ?? []).some((resource) => resource.checking)
  const administering = data?.administrator ?? false
  const asking = useLinkRequests(!administering)
  useEffect(() => {
    if (!checking) return

    const polling = window.setInterval(refetch, CHECKING_POLL)
    return () => window.clearInterval(polling)
  }, [checking, refetch])

  const closeAdding = () => {
    setAdding(null)
    if (!params.has('attach')) return

    const rest = new URLSearchParams(params)
    rest.delete('attach')
    setParams(rest, { replace: true })
  }

  if (loading && !data) return <Loader size="sm" color="var(--accent)" />
  if (error) return <Failed error={error} retry={refetch} />

  const active = (data?.resources ?? []) as Resource[]
  const resources = shelved
    ? [
        ...active,
        ...((shelf.data?.resources ?? []) as Resource[]).filter(
          (resource) => !active.some((held) => held.id === resource.id),
        ),
      ]
    : active
  const administrator = data?.administrator ?? false
  const linkUp = (data?.linkUp ?? null) as LinkUpInfo | null
  const transports = active
    .filter((resource) => resource.capabilities.includes('transport'))
    .sort((one, other) => reachable(other) - reachable(one))
    .map((resource) => resource.key)
  const groups = grouped(resources)
  const pooled = waitingForAny((data?.waitingForMachines ?? []) as Waiting[])
  const tools = (builtIn.data?.setup?.defaults ?? []) as BuiltInTool[]
  const addingTo = groups.find(
    (group) => group.place.key === adding && !group.place.local,
  )?.place
  const placeNamed = (id?: string | null) =>
    groups.find((group) => group.rows.some((row) => row.id === id))?.place
      .name ?? THIS_SERVER
  const choice = (resource: Resource): Choice => ({
    id: resource.id,
    key: resource.key,
    name: resource.name,
    place: placeNamed(resource.id),
  })
  const folders = active
    .filter((resource) => resource.space || resource.spacePossible)
    .map(choice)
  const models = active
    .filter((resource) => resource.capabilities.includes('inference'))
    .map(choice)

  const acts: Acts = {
    check: async (resource) => {
      const answered = await check.execute({ id: resource.id })

      if (!answered) return

      const checked = answered.checkResource?.resource

      if (checked?.offline) {
        say({
          text: `${named(resource)} is offline. ${told({ ...resource, ...checked })}.`,
        })
        refetch()
        return
      }

      say(
        answered.checkResource?.ok
          ? {
              text: answered.checkResource.resource.checking
                ? `${named(resource)} answers. Its models are being tried now.`
                : `${named(resource)} answers.`,
            }
          : {
              text: unanswered(
                named(resource),
                answered.checkResource?.resource.checkError,
              ),
              wrong: true,
            },
      )
      refetch()
    },
    sync: async (resource) => {
      const answered = await sync.execute({ id: resource.id })

      if (!answered) return

      say({ text: `${resource.key} is syncing.` })
      refetch()
    },
    takeDrops: async (resource) => {
      const answered = await takeDrops.execute({ id: resource.id })

      if (!answered) return

      say({ text: `Drops land in ${resource.key} now.` })
      refetch()
    },
    takeQuestions: async (resource) => {
      const answered = await takeQuestions.execute({ id: resource.id })

      if (!answered) return

      say({ text: `${resource.key} answers questions now.` })
      refetch()
    },
    takeBig: async (resource) => {
      const answered = await takeBig.execute({ id: resource.id })

      if (!answered) return

      say({ text: `Big files land in ${resource.key} now.` })
      refetch()
    },
    schedule: async (resource, seconds) => {
      const answered = await setInterval.execute({ id: resource.id, seconds })

      if (!answered) return false

      say({
        text: seconds
          ? `${resource.key} syncs every ${Math.round(seconds / 60)} minutes.`
          : `${resource.key} syncs on demand only.`,
      })
      refetch()
      return true
    },
    change: (resource) => setEditing(resource),
    history: (resource) => setHistory(resource),
    move: (resource) =>
      setMoving({
        kind: 'folder',
        source: { id: resource.id, key: resource.key },
      }),
    archive: putAway,
    organize: (resource) => setOrganizing(resource),
    steer: async (resource, action) => {
      if (action === 'roll_back' && resource) return setBacking(resource)

      const answered = await steering.execute({
        id: resource?.id,
        action,
      })
      if (!answered) return

      refetch()
      updating.refetch()
    },
    remove: (resource) => setRemoving(resource),
    share: async (resource, writable) => {
      const answered = await sharing.execute({ id: resource.id, writable })

      if (!answered) return

      say({
        text: `${resource.via ?? 'The machine'} was asked to share ${resource.key} ${writable ? 'writable' : 'read only'}. It shows here once xixo link restarts there.`,
      })
    },
    showTo: async (resource, everyone) => {
      const answered = await audience.execute({ id: resource.id, everyone })

      if (!answered) return

      say({
        text: everyone
          ? `Everyone here sees ${resource.key} now.`
          : `Only the operators of its machine see ${resource.key} now.`,
      })
      refetch()
    },
  }

  const at = opened && opened.landed === landed ? opened.key : landed
  const openGroup = at
    ? groups.find((group) => group.machine?.id === at || group.place.key === at)
    : undefined
  const openResource = openGroup
    ? undefined
    : resources.find((resource) => resource.id === at)
  const openPlace = openResource
    ? groups.find((group) => group.rows.includes(openResource))
    : undefined
  const openIt = (key: string) => setOpened({ key, landed })
  const switched = new Set(tools.map((tool) => tool.resourceId))

  return (
    <Page
      title="Resources"
      action={
        <button
          type="button"
          className="bar-key"
          aria-label="Add a resource"
          onClick={() => setAdding(LOCAL)}
        >
          <IconPlus size={22} />
        </button>
      }
    >
      {connectError && (
        <Alert
          color="red"
          title="That did not connect"
          withCloseButton
          onClose={() => {
            setConnectError(null)
            window.history.replaceState(null, '', window.location.pathname)
          }}
        >
          {connectError}
        </Alert>
      )}

      {linkingUp && linkUp && (
        <LinkUpDialog
          info={linkUp}
          requests={asking.requests}
          onClose={() => setLinkingUp(false)}
          onChanged={() => {
            asking.refetch()
            refetch()
          }}
        />
      )}

      {administrator && (
        <AskingLine
          requests={asking.requests}
          onReview={() => setLinkingUp(true)}
        />
      )}

      {addingTo && (
        <AddTo
          place={addingTo}
          held={active}
          administrator={administrator}
          onForm={(next) => {
            closeAdding()
            setForm(next)
          }}
          onClose={closeAdding}
        />
      )}

      {adding === LOCAL && (
        <Attach
          opened
          administrator={administrator}
          transports={transports}
          held={active}
          onLinkUp={
            administrator && linkUp
              ? () => {
                  closeAdding()
                  setLinkingUp(true)
                }
              : undefined
          }
          onClose={closeAdding}
          onAttached={() => {
            refetch()
            builtIn.refetch()
          }}
        />
      )}

      {form && (
        <Attach
          opened
          administrator={administrator}
          transports={transports}
          initialType={form.type}
          initialVia={form.via}
          initialKey={form.key}
          initialSettings={form.settings}
          held={active}
          onClose={() => setForm(null)}
          onAttached={refetch}
        />
      )}

      {editing && (
        <Attach
          opened
          transports={transports}
          editing={editing}
          onClose={() => setEditing(null)}
          onAttached={refetch}
        />
      )}

      {pooled && <p className="machine-waiting">{pooled}</p>}

      {groups.map((group) => {
        const rows = placed(
          group.rows.filter((resource) => !switched.has(resource.id)),
        )
        const trouble = [
          ...attention(group),
          group.machine ? troubled(group.machine) : null,
        ].find(Boolean)

        return (
          <Section
            key={group.place.key}
            title={group.place.name}
            icon={
              group.place.local ? (
                <IconServer size={20} />
              ) : (
                <MachineIcon
                  os={group.machine?.machine?.os}
                  system={group.machine?.machine?.system}
                  kind={group.machine?.machine?.kind}
                />
              )
            }
          >
            <Line
              icon={<IconInfoCircle size={20} />}
              name={`About ${group.place.name}`}
              says={
                trouble ??
                (group.machine ? stated(group.machine) : 'Where xixo runs')
              }
              trouble={Boolean(trouble)}
              faded={Boolean(group.machine?.archivedAt)}
              onClick={() => openIt(group.place.key)}
            />
            {rows.map((resource) => {
              const Glyph = glyphFor(resource.type)
              const busy = resource.syncing || resource.checking

              return (
                <Line
                  key={resource.id}
                  icon={<Glyph size={20} />}
                  name={titled(resource, group)}
                  badge={
                    resource.defaultStorage || resource.defaultInference
                      ? 'Default'
                      : null
                  }
                  says={`${typeName(resource.type)} · ${stated(resource)}`}
                  trouble={Boolean(troubled(resource))}
                  faded={Boolean(resource.archivedAt)}
                  value={busy ? <Loader size={16} color="gray" /> : null}
                  onClick={() => openIt(resource.id)}
                />
              )
            })}
          </Section>
        )
      })}

      {openGroup && (
        <MachineDialog
          key={openGroup.place.key}
          group={openGroup}
          putting={openGroup.machine ? putting === openGroup.machine.id : false}
          administrator={administrator}
          acts={acts}
          release={linked?.release}
          rollout={linked?.rollout}
          onAdd={() => setAdding(openGroup.place.key)}
          onChanged={() => {
            refetch()
            builtIn.refetch()
          }}
          onClose={closeResource}
        />
      )}

      {openResource && (
        <ResourceDialog
          key={openResource.id}
          resource={openResource}
          title={
            openPlace ? titled(openResource, openPlace) : named(openResource)
          }
          shared={shares(openPlace?.machine ?? null, openResource)}
          putting={putting === openResource.id}
          administrator={administrator}
          acts={acts}
          onClose={closeResource}
        />
      )}

      {tools.length > 0 && (
        <Section
          title="Built in"
          note={
            administrator
              ? 'These run on the xixo server, for everyone here.'
              : 'These run on the xixo server, for everyone here. An administrator can turn them off.'
          }
        >
          {tools.map((tool) => (
            <BuiltIn
              key={tool.key}
              tool={tool}
              locked={!administrator}
              onOpen={
                tool.resourceId
                  ? () => openIt(tool.resourceId as string)
                  : undefined
              }
              onChanged={() => {
                refetch()
                builtIn.refetch()
              }}
            />
          ))}
        </Section>
      )}

      <Organizers
        folders={folders}
        models={models}
        administrator={administrator}
        opening={organizing ? choice(organizing) : null}
        onOpened={() => setOrganizing(null)}
      />

      {backing && (
        <Sure
          opened
          onClose={() => setBacking(null)}
          onSure={async () => {
            const held = backing
            setBacking(null)
            const answered = await steering.execute({
              id: held.id,
              action: 'roll_back',
            })
            if (answered) {
              refetch()
              updating.refetch()
            }
          }}
          title={`Roll back ${named(backing)}?`}
          verb="Roll back"
          loading={steering.loading}
        >
          xixo link on the machine goes back to the release before, which it
          still holds. xixo offers the current release again at its next
          rollout.
        </Sure>
      )}

      {linked && (
        <Fleet
          linked={linked}
          busy={steering.loading}
          onSteer={(action) => acts.steer(null, action)}
        />
      )}

      <Section label="Archived resources">
        <Line
          name="Show archived"
          value={
            <Switch
              aria-label="Show archived"
              checked={shelved}
              onChange={(event) => setShelved(event.currentTarget.checked)}
            />
          }
        />
      </Section>

      {!administrator && (
        <Section
          label="Administrator"
          note="Administrators can link machines, and change the places everyone shares. You stay signed in."
        >
          <Line
            tone="act"
            name="Continue as an administrator"
            href={administratorSignIn()}
          />
        </Section>
      )}

      {history && (
        <RunsDialog resource={history} onClose={() => setHistory(null)} />
      )}

      <Move moving={moving} onClose={() => setMoving(null)} />

      {removing && (
        <Sure
          opened
          onClose={() => setRemoving(null)}
          title={`Remove ${named(removing)}?`}
          verb="Remove"
          loading={remove.loading}
          onSure={() => deleteIt(removing)}
        >
          {removalNote(removing)}
        </Sure>
      )}
    </Page>
  )
}

export function administratorSignIn() {
  const url = new URL(
    session.loginUrl({ returnTo: window.location.pathname }),
    window.location.origin,
  )
  url.searchParams.set('privilege', 'admin')

  return `${url.pathname}${url.search}`
}

interface Acts {
  check: (resource: Resource) => void
  sync: (resource: Resource) => void
  takeDrops: (resource: Resource) => void
  takeQuestions: (resource: Resource) => void
  takeBig: (resource: Resource) => void
  schedule: (resource: Resource, seconds: number | null) => Promise<boolean>
  change: (resource: Resource) => void
  history: (resource: Resource) => void
  move: (resource: Resource) => void
  organize: (resource: Resource) => void
  archive: (resource: Resource, archived: boolean) => void
  remove: (resource: Resource) => void
  share: (resource: Resource, writable: boolean) => void
  showTo: (resource: Resource, everyone: boolean) => void
  steer: (resource: Resource | null, action: string) => void
}

function MachineDialog({
  group,
  putting,
  administrator,
  acts,
  release,
  rollout,
  onAdd,
  onChanged,
  onClose,
}: {
  group: Group
  putting: boolean
  administrator: boolean
  acts: Acts
  release?: string | null
  rollout?: Rollout | null
  onAdd: () => void
  onChanged: () => void
  onClose: () => void
}) {
  const { machine: resource, place } = group
  const machine = resource?.machine
  const said = machine ? facts(machine, release) : []
  const heard = Boolean(
    machine && (machine.linked || machine.connected || machine.seenAt),
  )
  const used = !resource?.archivedAt
  const addable =
    used &&
    administrator &&
    (place.services.length > 0 || place.git) &&
    !place.local
  const shared = sharedAs(place.folders, group.rows)
  const writable = new Set(machine?.writable ?? [])
  const steers = Boolean(used && administrator && machine && steerable(machine))

  return (
    <Modal
      opened
      onClose={onClose}
      title={place.name}
      size={620}
      closeButtonProps={{ 'aria-label': `Close ${place.name}` }}
    >
      <div className="inset-page">
        {attention(group).map((line) => (
          <p key={line} className="inset-trouble">
            {line}
          </p>
        ))}

        {said.length > 0 && <p className="machine-facts">{said.join(' · ')}</p>}

        {resource && <Details resource={resource} acts={acts} />}

        {place.local && administrator && <ServerBuild />}

        {resource && used && heard && (
          <Plan
            resource={resource}
            administrator={administrator}
            onChanged={onChanged}
          />
        )}

        {resource && heard && (
          <Section
            title="Shared folders"
            note={
              shared.length > 0
                ? null
                : resource.key === LOCAL
                  ? 'It shares no folders yet.'
                  : 'It shares no folders yet. Run the link-up command on the machine again with the folders to share.'
            }
          >
            {shared.map(({ folder, held }) => (
              <Line
                key={folder}
                icon={<IconFolder size={20} />}
                name={<span className="mono">{folder}</span>}
                says={[
                  ...held.map((one) => plural(one.itemsCount, 'item')),
                  held.some((one) => one.forOperators)
                    ? 'only its operators'
                    : null,
                ]
                  .filter(Boolean)
                  .join(' · ')}
                value={
                  MODES[
                    held.some((one) => one.space)
                      ? 'space'
                      : writable.has(folder)
                        ? 'write'
                        : 'read'
                  ]
                }
              />
            ))}
          </Section>
        )}

        {resource && (
          <Section label={`What to do with ${place.name}`}>
            {addable && (
              <Line tone="act" name={`Add to ${place.name}`} onClick={onAdd} />
            )}
            {used && resource.manageable && resource.changeable && (
              <Line
                tone="act"
                name="Change"
                onClick={() => acts.change(resource)}
              />
            )}
            {used && (
              <Line
                tone="act"
                name="Check it answers"
                disabled={resource.checking}
                onClick={() => acts.check(resource)}
              />
            )}
            {steers && machine && canUpdateNow(machine) && (
              <Line
                tone="act"
                name="Update xixo link now"
                onClick={() => acts.steer(resource, 'update_now')}
              />
            )}
            {steers && machine && canGoFirst(machine, rollout) && (
              <Line
                tone="act"
                name="Update it first"
                onClick={() => acts.steer(resource, 'first')}
              />
            )}
            {steers && (
              <Line
                tone="act"
                name="Roll xixo link back…"
                onClick={() => acts.steer(resource, 'roll_back')}
              />
            )}
            <Line
              tone="act"
              name="What it has done"
              onClick={() => acts.history(resource)}
            />
          </Section>
        )}

        {resource && (
          <Leaving
            resource={resource}
            removable={resource.key !== LOCAL}
            administrator={administrator}
            putting={putting}
            acts={acts}
          />
        )}
      </div>
    </Modal>
  )
}

function Leaving({
  resource,
  removable,
  administrator,
  putting,
  acts,
}: {
  resource: Resource
  removable: boolean
  administrator: boolean
  putting: boolean
  acts: Acts
}) {
  if (resource.locked) return null

  if (!resource.manageable)
    return administrator ? (
      <p className="inset-note">
        Only its owner, or someone who operates its machine, can change or
        remove it.
      </p>
    ) : (
      <Section
        label="Administrator"
        note="Administrators can change and remove the places everyone shares."
      >
        <Line
          tone="act"
          name="Continue as an administrator"
          href={administratorSignIn()}
        />
      </Section>
    )

  return (
    <Section
      label="Archive or remove"
      note={
        removable
          ? 'Archiving stops syncing and keeps what xixo found. Removing deletes it from xixo.'
          : resource.type === MACHINE
            ? 'Archiving stops syncing and keeps what xixo found.'
            : 'Archiving stops syncing and keeps what xixo found. To remove it, stop sharing it on its machine first.'
      }
    >
      <Line
        tone="act"
        name={resource.archivedAt ? 'Bring it back' : 'Archive'}
        disabled={putting}
        onClick={() => acts.archive(resource, !resource.archivedAt)}
      />
      {removable && (
        <Line
          tone="danger"
          name="Remove"
          disabled={putting}
          onClick={() => acts.remove(resource)}
        />
      )}
    </Section>
  )
}

function Plan({
  resource,
  administrator,
  onChanged,
}: {
  resource: Resource
  administrator: boolean
  onChanged: () => void
}) {
  const plan = useAloud(SetMachinePlanDocument, 'That could not be changed.')
  const pause = useAloud(
    RequestMachineUpdateDocument,
    'That could not be changed.',
  )
  const [switching, setSwitching] = useState<string | null>(null)
  const machine = resource.machine
  if (!machine) return null

  const lines: PlanLine[] = [
    ...machine.plan,
    ...(machine.updatesItself
      ? [
          {
            key: 'updates',
            says: 'Update xixo link automatically.',
            why: machine.updates ? null : 'Updates are paused.',
            on: machine.updates,
            possible: true,
          },
        ]
      : []),
  ]
  if (lines.length === 0) return null

  const flip = async (line: PlanLine, on: boolean) => {
    setSwitching(line.key)
    const answered =
      line.key === 'updates'
        ? await pause.execute({
            id: resource.id,
            action: on ? 'resume' : 'pause',
          })
        : await plan.execute({ id: resource.id, key: line.key, on })
    setSwitching(null)
    if (answered) onChanged()
  }

  return (
    <Section title="What it does">
      {lines.map((line) => {
        const on = line.possible && line.on

        return (
          <Line
            key={line.key}
            name={line.says}
            says={line.why}
            value={
              administrator && machine.linked ? (
                <Switch
                  aria-label={line.says}
                  checked={on}
                  disabled={!line.possible || switching === line.key}
                  onChange={(event) => flip(line, event.currentTarget.checked)}
                />
              ) : line.possible ? (
                on ? (
                  'On'
                ) : (
                  'Off'
                )
              ) : (
                'Not possible'
              )
            }
          />
        )
      })}
    </Section>
  )
}

function ResourceDialog({
  resource,
  title,
  shared,
  putting,
  administrator,
  acts,
  onClose,
}: {
  resource: Resource
  title: string
  shared: boolean
  putting: boolean
  administrator: boolean
  acts: Acts
  onClose: () => void
}) {
  const used = !resource.archivedAt
  const manages = resource.manageable && used
  const stores = resource.capabilities.includes('storage')
  const folder =
    resource.type === 'filesystem' && (resource.movable || resource.copyable)
  const showable = resource.type === 'filesystem' && !resource.personal
  const trouble = troubled(resource)
  const organizes =
    resource.space ||
    (administrator && (resource.spacePossible || resource.copyable))

  return (
    <Modal
      opened
      onClose={onClose}
      title={title}
      size={620}
      closeButtonProps={{ 'aria-label': `Close ${title}` }}
    >
      <div className="inset-page">
        {trouble && <p className="inset-trouble">{trouble}</p>}

        {resource.emptiedAt && (
          <p className="inset-trouble">
            The sync {ago(resource.emptiedAt)} found nothing here, so its items
            stay until a sync finds files again.
          </p>
        )}

        <Details resource={resource} acts={acts} />

        {administrator && manages && (folder || showable) && (
          <Section
            title="Sharing"
            note={
              folder
                ? 'Take files lets xixo save and move files into this folder. It changes once the machine connects again.'
                : null
            }
          >
            {folder && (
              <Line
                name="Take files"
                value={
                  <Switch
                    aria-label="Take files"
                    checked={Boolean(resource.movable)}
                    onChange={(event) =>
                      acts.share(resource, event.currentTarget.checked)
                    }
                  />
                }
              />
            )}
            {showable && (
              <Line
                name="Show to everyone"
                value={
                  <Switch
                    aria-label="Show to everyone"
                    checked={!resource.forOperators}
                    onChange={(event) =>
                      acts.showTo(resource, event.currentTarget.checked)
                    }
                  />
                }
              />
            )}
          </Section>
        )}

        <Section label={`What to do with ${title}`}>
          {manages && resource.delegated && resource.connectUrl && (
            <Line
              tone="act"
              name={
                resource.needsConnect
                  ? resource.connectedBy
                    ? 'Reconnect'
                    : 'Connect'
                  : 'Connect again'
              }
              href={resource.connectUrl}
            />
          )}
          {manages && resource.changeable && (
            <Line
              tone="act"
              name="Change"
              onClick={() => acts.change(resource)}
            />
          )}
          {used && resource.syncable && (
            <Line
              tone="act"
              name="Sync now"
              disabled={resource.syncing}
              onClick={() => acts.sync(resource)}
            />
          )}
          {used && (
            <Line
              tone="act"
              name="Check it answers"
              disabled={resource.checking}
              onClick={() => acts.check(resource)}
            />
          )}
          {administrator && manages && stores && !resource.defaultStorage && (
            <Line
              tone="act"
              name="Make it the default storage"
              onClick={() => acts.takeDrops(resource)}
            />
          )}
          {administrator &&
            manages &&
            stores &&
            !resource.defaultLargeFiles && (
              <Line
                tone="act"
                name="Send big files here"
                onClick={() => acts.takeBig(resource)}
              />
            )}
          {administrator &&
            manages &&
            resource.capabilities.includes('inference') &&
            !resource.defaultInference && (
              <Line
                tone="act"
                name="Use it for models by default"
                onClick={() => acts.takeQuestions(resource)}
              />
            )}
          {used && resource.movable && (
            <Line
              tone="act"
              name="Move files…"
              onClick={() => acts.move(resource)}
            />
          )}
          {used && organizes && (
            <Line
              tone="act"
              name="Organize…"
              onClick={() => acts.organize(resource)}
            />
          )}
          <Line
            tone="act"
            name="What it has done"
            onClick={() => acts.history(resource)}
          />
        </Section>

        <Leaving
          resource={resource}
          removable={!shared || !used}
          administrator={administrator}
          putting={putting}
          acts={acts}
        />
      </div>
    </Modal>
  )
}

function Details({ resource, acts }: { resource: Resource; acts: Acts }) {
  const machine = resource.machine
  const folder = resource.settings.folder
  const defaults = [
    resource.defaultStorage ? 'new files' : null,
    resource.defaultLargeFiles ? 'big files' : null,
    resource.defaultInference ? 'models' : null,
  ].filter((line): line is string => Boolean(line))
  const rows: [string, ReactNode][] = [
    ['Type', typeName(resource.type)],
    [
      'Key',
      <span key="key" className="mono">
        {resource.key}
      </span>,
    ],
    ...(machine
      ? []
      : ([['Items', resource.itemsCount.toLocaleString()]] as [
          string,
          ReactNode,
        ][])),
    ['State', stated(resource)],
  ]

  if (folder)
    rows.push([
      'Folder',
      <span key="folder" className="mono">{`${folder}`}</span>,
    ])
  if (resource.cloneUrl)
    rows.push([
      'Clone address',
      <CopyButton key="clone" value={resource.cloneUrl}>
        {({ copied, copy }) => (
          <button
            type="button"
            className="line-copy"
            aria-label={`Copy the clone address of ${named(resource)}`}
            onClick={copy}
          >
            <span className="mono">
              {copied ? 'Copied' : resource.cloneUrl}
            </span>
          </button>
        )}
      </CopyButton>,
    ])
  if (resource.byteLimit)
    rows.push([
      'Used',
      `${stored(resource.usedBytes)} of ${stored(resource.byteLimit)}`,
    ])
  if (defaults.length > 0) rows.push(['Default for', defaults.join(', ')])
  if (resource.personal || resource.forOperators)
    rows.push([
      'Who sees it',
      resource.personal ? 'Only you' : 'Only its operators',
    ])
  if (resource.via && resource.type !== MACHINE)
    rows.push(['Reached through', resource.via])

  if (resource.syncable)
    rows.push([
      'Syncs',
      <Every
        key="every"
        resource={resource}
        onKeep={resource.manageable ? acts.schedule : undefined}
      />,
    ])

  if (machine) {
    const held = [machine.hostname, machine.os, machine.arch]
      .filter(Boolean)
      .join(', ')
    const health = [upFor(machine.uptime), memory(machine), ...disks(machine)]
      .filter(Boolean)
      .join('. ')

    if (held) rows.push(['Machine', held])
    if (resource.via) rows.push(['Reached through', resource.via])
    if (machine.version) rows.push(['xixo link', machine.version])
    if (machine.unread.length > 0)
      rows.push(['Cannot read', cannotRead(machine.unread)])
    rows.push([
      'Offers MCP clients',
      machine.tools.length > 0 ? machine.tools.join(', ') : 'no tools',
    ])
    rows.push([
      'Whole files',
      machine.lends ? 'xixo may fetch them' : 'stay on the machine',
    ])
    if (machine.services.length > 0)
      rows.push([
        'Model servers',
        machine.services
          .map(
            (service) =>
              `${SERVERS[service.kind] ?? service.kind} on port ${service.port}`,
          )
          .join('\n'),
      ])
    if (health) rows.push(['Health', health])
    if (Number(machine.carried) > 0)
      rows.push([
        'Carried',
        `${sized(machine.carried)} between machines through the server in 30 days`,
      ])
  }

  if (resource.sight) rows.push(['Images', resource.sight])

  rows.push([
    'Checked',
    resource.checkedAt ? ago(resource.checkedAt) : 'not yet',
  ])
  if (resource.checkError)
    rows.push(['What it said', unraised(resource.checkError)])

  return (
    <Section label="Details">
      {rows.map(([term, value]) => (
        <Line key={term} name={term} value={value} />
      ))}
    </Section>
  )
}

function Every({
  resource,
  onKeep,
}: {
  resource: Resource
  onKeep?: (resource: Resource, seconds: number | null) => Promise<boolean>
}) {
  const [open, setOpen] = useState(false)
  const [minutes, setMinutes] = useState<number | string>(
    resource.syncInterval ? resource.syncInterval / 60 : '',
  )
  const [busy, setBusy] = useState(false)

  const said = resource.syncing
    ? 'syncing now'
    : [
        resource.syncInterval
          ? `every ${Math.round(resource.syncInterval / 60)} min`
          : 'on demand',
        resource.syncedAt ? `synced ${dated(resource.syncedAt)}` : null,
      ]
        .filter(Boolean)
        .join(' · ')

  if (!onKeep) {
    return (
      <span className="rdetails-when">
        <IconClock size={13} />
        {said}
      </span>
    )
  }

  return (
    <Popover
      opened={open}
      onChange={setOpen}
      position="top-start"
      width={260}
      shadow="xl"
      radius="md"
      trapFocus
    >
      <Popover.Target>
        <button
          type="button"
          className="rdetails-when rdetails-every"
          aria-label={`Sync schedule for ${resource.key}: ${said}`}
          onClick={() => setOpen((held) => !held)}
        >
          <IconClock size={13} />
          {said}
        </button>
      </Popover.Target>
      <Popover.Dropdown>
        <form
          className="every-form"
          onSubmit={async (event) => {
            event.preventDefault()

            const value = Number(minutes)
            const seconds = value > 0 ? Math.round(value * 60) : null

            setBusy(true)
            const kept = await onKeep(resource, seconds).finally(() =>
              setBusy(false),
            )

            if (kept) setOpen(false)
          }}
        >
          <div className="label">Sync every</div>
          <div className="every-row">
            <NumberInput
              min={1}
              hideControls
              placeholder="on demand"
              aria-label={`Minutes between syncs of ${resource.key}`}
              value={minutes}
              onChange={setMinutes}
              rightSection={<span className="every-unit">min</span>}
              rightSectionWidth={44}
              style={{ flex: 1 }}
            />
            <Button type="submit" color="brand" loading={busy}>
              Keep
            </Button>
          </div>
          <div className="every-note">
            Leave it empty to sync on demand only.
          </div>
        </form>
      </Popover.Dropdown>
    </Popover>
  )
}
