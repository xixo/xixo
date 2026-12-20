import {
  ActionIcon,
  Alert,
  Button,
  CopyButton,
  Loader,
  Menu,
  Modal,
  NumberInput,
  Popover,
  Switch,
} from '@mantine/core'
import {
  IconArchive,
  IconArchiveOff,
  IconArrowBackUp,
  IconArrowsMove,
  IconArrowUpRight,
  IconCheck,
  IconChevronDown,
  IconClock,
  IconDots,
  IconFolder,
  IconHistory,
  IconLock,
  IconPencil,
  IconPlugConnected,
  IconPlus,
  IconRefresh,
  IconServer,
  IconShieldLock,
  IconSparkles,
  IconStar,
  IconTrash,
  IconUsers,
} from '@tabler/icons-react'
import {
  type CSSProperties,
  type ReactNode,
  type RefObject,
  useEffect,
  useRef,
  useState,
} from 'react'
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
  does,
  humane,
  lastSeen,
  memory,
  reads,
  sized,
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
import {
  AskingLine,
  type Gpu,
  LinkUpDialog,
  type LinkUpInfo,
  LinkUpTile,
  type PlanLine,
  useLinkRequests,
} from './LinkUp'
import { MachineIcon } from './MachineIcon'
import { Move, type Moving } from './Move'
import { type Choice, Organizers } from './Organizer'
import { RunsDialog } from './Runs'
import { useAloud, useSay } from './Say'
import { Intro } from './Settings'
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

const SYSTEMS: Record<string, string> = {
  darwin: 'macOS',
  linux: 'Linux',
  windows: 'Windows',
}

interface Status {
  tone: string
  said: string | null
  busy: boolean
  wrong: boolean
}

function status(resource: Resource): Status {
  const machine = resource.machine

  if (resource.syncing)
    return { tone: 'var(--busy)', said: 'syncing', busy: true, wrong: false }
  if (resource.needsConnect)
    return {
      tone: 'var(--bad)',
      said: resource.connectedBy ? 'needs reconnecting' : 'not connected',
      busy: false,
      wrong: true,
    }
  if (resource.checking)
    return { tone: 'var(--busy)', said: 'checking', busy: true, wrong: false }
  if (machine && !machine.linked && resource.key !== LOCAL)
    return {
      tone: 'var(--edge)',
      said: 'not linked',
      busy: false,
      wrong: false,
    }
  if (machine)
    return machine.connected
      ? { tone: 'var(--ok)', said: 'online', busy: false, wrong: false }
      : {
          tone: 'var(--away)',
          said: ['offline', lastSeen(machine)].filter(Boolean).join(' · '),
          busy: false,
          wrong: false,
        }
  if (resource.offline)
    return {
      tone: 'var(--away)',
      said: resource.offlineLastSeenAt
        ? `offline · last seen ${ago(resource.offlineLastSeenAt)}`
        : 'offline',
      busy: false,
      wrong: false,
    }
  if (resource.checkedAt && !resource.healthy)
    return { tone: 'var(--bad)', said: 'not working', busy: false, wrong: true }

  return { tone: 'var(--ok)', said: null, busy: false, wrong: false }
}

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

function system(machine: Resource) {
  if (machine.key === LOCAL) return does(machine)

  const held = machine.machine
  const os = held?.os ? (SYSTEMS[held.os] ?? held.os) : null

  return (
    [held?.hostname !== machine.key ? held?.hostname : null, os, held?.arch]
      .filter(Boolean)
      .join(' · ') || does(machine)
  )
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

const PLAN_KEYS: Record<string, string> = {
  catalog: 'Catalog',
  keep: 'Keep',
  extract: 'Extract',
  models: 'Models',
  updates: 'Updates',
}

const CHIPS: Record<string, [string, string | null]> = {
  catalog: ['Catalogs', null],
  keep: ['Keeps files', 'Keeps nothing'],
  extract: ['Extracts text', null],
  models: ['Runs models', null],
}

function chips(machine: NonNullable<Resource['machine']>) {
  return machine.plan.flatMap((line) => {
    const [on, off] = CHIPS[line.key] ?? [line.says, null]
    const said = line.on && line.possible ? on : off

    return said ? [said] : []
  })
}

function sorted(rows: Resource[]) {
  const folders = rows.filter((resource) => resource.type === 'filesystem')
  const storage = rows.filter(
    (resource) =>
      resource.type !== 'filesystem' &&
      resource.capabilities.includes('storage'),
  )
  const models = rows.filter(
    (resource) =>
      !storage.includes(resource) &&
      resource.type !== 'filesystem' &&
      resource.capabilities.includes('inference'),
  )
  const repositories = rows.filter((resource) => resource.type === REPOSITORY)
  const agents = rows.filter(
    (resource) =>
      !folders.includes(resource) &&
      !storage.includes(resource) &&
      !models.includes(resource) &&
      !repositories.includes(resource) &&
      resource.type !== MACHINE,
  )

  return { folders, storage, models, repositories, agents }
}

function summary(group: Group) {
  const { folders, storage, models, repositories, agents } = sorted(group.rows)
  const items = folders.reduce((sum, resource) => sum + resource.itemsCount, 0)
  const shared = Math.max(
    group.machine?.machine?.folders.length ?? 0,
    folders.length,
  )

  return [
    shared > 0
      ? `${plural(shared, 'folder')}${items > 0 ? `, ${plural(items, 'item')}` : ''}`
      : null,
    storage.length > 0 ? storage.map(named).join(', ') : null,
    models.length > 0 ? models.map(named).join(', ') : null,
    repositories.length > 0
      ? plural(repositories.length, 'repository', 'repositories')
      : null,
    agents.length > 0 ? `${plural(agents.length, 'tool')} for agents` : null,
  ]
    .filter(Boolean)
    .join(' · ')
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
    archived: shelved,
  })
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
    'That resource could not be put away.',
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
    'That resource could not be deleted.',
  )
  const [deleting, setDeleting] = useState<Resource | null>(null)

  const deleteIt = async (resource: Resource) => {
    const answered = await remove.execute({ id: resource.id })

    if (!answered) return

    const places = answered.deleteResource?.places ?? 0

    setDeleting(null)
    say({
      text: `${resource.key} is deleted. xixo stopped pointing at ${places} ${places === 1 ? 'place' : 'places'} in it.`,
    })
    refetch()
  }

  const putAway = async (resource: Resource, archived: boolean) => {
    setPutting(resource.id)

    const answered = await archive
      .execute({ id: resource.id, archived })
      .finally(() => setPutting(null))

    if (!answered) return

    say({
      text: archived
        ? `${resource.key} is put away. What it catalogued stays where it is.`
        : `${resource.key} is back in use.`,
    })
    refetch()
    builtIn.refetch()
  }
  const [params, setParams] = useSearchParams()
  const [adding, setAdding] = useState<string | null>(
    params.has('attach') ? LOCAL : null,
  )
  const builtIn = useQuery(SetupDocument)
  const [form, setForm] = useState<Form | null>(null)
  const [editing, setEditing] = useState<Editing | null>(null)
  const [linkingUp, setLinkingUp] = useState(false)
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
  const arrived = useRef<HTMLElement | null>(null)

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

  const resources = (data?.resources ?? []) as Resource[]
  const administrator = data?.administrator ?? false
  const linkUp = (data?.linkUp ?? null) as LinkUpInfo | null
  const transports = resources
    .filter((resource) => resource.capabilities.includes('transport'))
    .sort((one, other) => reachable(other) - reachable(one))
    .map((resource) => resource.key)
  const groups = shelved ? [] : grouped(resources)
  const pooled = shelved
    ? null
    : waitingForAny((data?.waitingForMachines ?? []) as Waiting[])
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
  const folders = resources
    .filter((resource) => resource.space || resource.spacePossible)
    .map(choice)
  const models = resources
    .filter((resource) => resource.capabilities.includes('inference'))
    .map(choice)

  const acts: Acts = {
    check: async (resource) => {
      const answered = await check.execute({ id: resource.id })

      if (!answered) return

      const checked = answered.checkResource?.resource

      if (checked?.offline) {
        say({
          text: `${resource.key} is offline. ${told({ ...resource, ...checked })}.`,
        })
        refetch()
        return
      }

      say(
        answered.checkResource?.ok
          ? {
              text: answered.checkResource.resource.checking
                ? `${resource.key} answers. Its models are being tried now.`
                : `${resource.key} answers.`,
            }
          : {
              text:
                unraised(answered.checkResource?.resource.checkError) ??
                `${resource.key} did not answer.`,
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
    putAway,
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
    remove: (resource) => setDeleting(resource),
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

  const drops = resources.find((resource) => resource.defaultStorage)
  const questions = resources.find((resource) => resource.defaultInference)
  const groupOf = (id?: string | null) =>
    id
      ? (groups.find(
          (group) =>
            group.machine?.id === id ||
            group.place.key === id ||
            group.rows.some((held) => held.id === id),
        ) ?? null)
      : null
  const openGroup =
    opened && opened.landed === landed ? groupOf(opened.key) : groupOf(landed)
  const openMachine = (key: string) => setOpened({ key, landed })
  const closeMachine = () => {
    setOpened({ key: null, landed })
    if (landed) navigate('/settings/resources', { replace: true })
  }
  const goTo = (resource: Resource) =>
    openMachine(groupOf(resource.id)?.place.key ?? LOCAL)

  const row = (resource: Resource, group?: Group, mode?: Mode) => (
    <ResourceRow
      key={resource.id}
      resource={resource}
      mode={mode ?? null}
      through={
        group?.place.local &&
        resource.via &&
        resource.via !== LOCAL &&
        resource.type !== MACHINE
          ? resource.via
          : null
      }
      away={Boolean(
        group?.machine?.machine?.linked && !group.machine.machine.connected,
      )}
      landed={resource.id === landed}
      landedRef={resource.id === landed ? arrived : undefined}
      putting={putting === resource.id}
      administrator={administrator}
      acts={acts}
    />
  )

  return (
    <div className="settings-page">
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

      <Intro
        title="Resources"
        lead={
          shelved
            ? 'Put away, and still holding everything they ever catalogued.'
            : 'Each machine, and what lives on it or is reached from it.'
        }
      >
        <div className="switcher" data-wide="true">
          <button
            type="button"
            data-on={!shelved}
            aria-pressed={!shelved}
            onClick={() => setShelved(false)}
          >
            In use
          </button>
          <button
            type="button"
            data-on={shelved}
            aria-pressed={shelved}
            onClick={() => setShelved(true)}
          >
            Put away
          </button>
        </div>

        {!shelved && (
          <Button
            variant="default"
            leftSection={<IconPlus size={16} />}
            onClick={() => setAdding(LOCAL)}
          >
            Add
          </Button>
        )}
      </Intro>

      {!administrator && !shelved && (
        <p className="quiet-note">
          <IconShieldLock size={15} />
          <span>Places everyone shares are changed by an administrator.</span>
          <a href={administratorSignIn()}>Sign in as one</a>
        </p>
      )}

      {!shelved && (
        <p className="defaults-line">
          <span>
            <IconStar size={14} />
            {drops ? (
              <>
                Drops land in{' '}
                <button type="button" onClick={() => goTo(drops)}>
                  {named(drops)}
                </button>{' '}
                on {placeNamed(drops.id)}
              </>
            ) : (
              'Nothing takes drops yet'
            )}
          </span>
          <span>
            <IconSparkles size={14} />
            {questions ? (
              <>
                Questions go to{' '}
                <button type="button" onClick={() => goTo(questions)}>
                  {named(questions)}
                </button>{' '}
                on {placeNamed(questions.id)}
              </>
            ) : (
              'Nothing answers questions yet'
            )}
          </span>
        </p>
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

      {!shelved && linked && (
        <Fleet
          linked={linked}
          busy={steering.loading}
          onSteer={(action) => acts.steer(null, action)}
        />
      )}

      {!shelved && administrator && (
        <AskingLine
          requests={asking.requests}
          onReview={() => setLinkingUp(true)}
        />
      )}

      {addingTo && (
        <AddTo
          place={addingTo}
          held={resources}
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
          held={resources}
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
          held={resources}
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

      {groups.length > 0 && (
        <div className="machine-grid">
          {groups.map((group) => (
            <MachineTile
              key={group.place.key}
              group={group}
              release={linked?.release}
              onOpen={() => openMachine(group.place.key)}
            />
          ))}
        </div>
      )}

      {openGroup && (
        <MachineDialog
          key={openGroup.place.key}
          group={openGroup}
          putting={openGroup.machine ? putting === openGroup.machine.id : false}
          administrator={administrator}
          acts={acts}
          release={linked?.release}
          rollout={linked?.rollout}
          tools={openGroup.place.local ? tools : []}
          onAdd={() => setAdding(openGroup.place.key)}
          onChanged={() => {
            refetch()
            builtIn.refetch()
          }}
          onClose={closeMachine}
          row={(resource, mode) => row(resource, openGroup, mode)}
        />
      )}

      {!shelved && (
        <Organizers
          folders={folders}
          models={models}
          administrator={administrator}
          opening={organizing ? choice(organizing) : null}
          onOpened={() => setOrganizing(null)}
        />
      )}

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

      {!shelved && administrator && linkUp && (
        <LinkUpTile onLinkUp={() => setLinkingUp(true)} />
      )}

      {shelved && resources.length > 0 && (
        <section className="machine-card">
          <ul className="machine-rows">
            {resources.map((resource) => row(resource))}
          </ul>
        </section>
      )}

      {history && (
        <RunsDialog resource={history} onClose={() => setHistory(null)} />
      )}

      <Move moving={moving} onClose={() => setMoving(null)} />

      {deleting && (
        <Sure
          opened
          onClose={() => setDeleting(null)}
          title={`Delete ${deleting.key}?`}
          verb="Delete it"
          loading={remove.loading}
          onSure={() => deleteIt(deleting)}
        >
          xixo stops pointing at the{' '}
          <strong>
            {deleting.itemsCount.toLocaleString()}{' '}
            {deleting.itemsCount === 1 ? 'item' : 'items'}
          </strong>{' '}
          it catalogued and frees the key <strong>{deleting.key}</strong>. An
          item found nowhere else is forgotten, unless it has a note, a
          lifetime, or a tag or connection someone made. What the resource holds
          is not touched, except a <span className="mono">database</span>{' '}
          resource, whose files live in xixo and are deleted with it.
        </Sure>
      )}

      {shelved && resources.length === 0 && (
        <div className="settings-empty">
          Nothing has been put away. A resource you stop using goes here, and
          what it catalogued stays searchable until you delete it.
        </div>
      )}
    </div>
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
  putAway: (resource: Resource, archived: boolean) => void
  remove: (resource: Resource) => void
  share: (resource: Resource, writable: boolean) => void
  showTo: (resource: Resource, everyone: boolean) => void
  steer: (resource: Resource | null, action: string) => void
}

function MachineTile({
  group,
  release,
  onOpen,
}: {
  group: Group
  release?: string | null
  onOpen: () => void
}) {
  const { machine: resource, place } = group
  const machine = resource?.machine
  const state = resource ? status(resource) : null
  const away = Boolean(machine?.linked && !machine.connected)
  const said = summary(group)
  const link = machine
    ? [
        waitingOn(machine.waiting, machine.connected),
        updateFact(machine, release ?? machine.release),
      ]
        .filter(Boolean)
        .join(' · ')
    : null
  const labels = machine ? chips(machine) : []

  return (
    <section
      className="machine-tile"
      data-away={away}
      aria-labelledby={`machine-${place.key}`}
      style={{ '--state': state?.tone } as CSSProperties}
    >
      <div className="machine-tile-head">
        <span className="machine-icon">
          {place.local ? (
            <IconServer size={20} />
          ) : (
            <MachineIcon
              os={machine?.os}
              system={machine?.system}
              kind={machine?.kind}
            />
          )}
        </span>
        <div className="machine-name">
          <h2 id={`machine-${place.key}`} className="machine-title">
            <button type="button" className="machine-open" onClick={onOpen}>
              {place.name}
            </button>
          </h2>
          <div className="machine-sub">
            {resource ? system(resource) : 'Where xixo runs'}
          </div>
        </div>
      </div>

      {state?.said && (
        <span
          className="machine-state"
          data-busy={state.busy}
          title={resource ? told(resource) : undefined}
        >
          {state.said}
        </span>
      )}

      {attention(group).map((line) => (
        <div key={line} className="rrow-notice">
          {line}
        </div>
      ))}

      {said && <p className="machine-summary">{said}</p>}
      {link && <p className="machine-facts">{link}</p>}

      {labels.length > 0 && (
        <ul className="machine-chips" aria-label={`What ${place.name} does`}>
          {labels.map((label) => (
            <li key={label}>{label}</li>
          ))}
        </ul>
      )}
    </section>
  )
}

function MachineDialog({
  group,
  putting,
  administrator,
  acts,
  tools,
  release,
  rollout,
  onAdd,
  onChanged,
  onClose,
  row,
}: {
  group: Group
  putting: boolean
  administrator: boolean
  acts: Acts
  tools: BuiltInTool[]
  release?: string | null
  rollout?: Rollout | null
  onAdd: () => void
  onChanged: () => void
  onClose: () => void
  row: (resource: Resource, mode?: Mode) => ReactNode
}) {
  const [open, setOpen] = useState(false)
  const { machine: resource, place } = group
  const machine = resource?.machine
  const state = resource ? status(resource) : null
  const away = Boolean(machine?.linked && !machine.connected)
  const said = machine ? facts(machine, release) : []
  const heard = Boolean(
    machine && (machine.linked || machine.connected || machine.seenAt),
  )
  const addable =
    (administrator || place.local) &&
    (place.local || place.services.length > 0 || place.git)
  const shared = sharedAs(place.folders, group.rows)
  const shown = new Set(
    shared.flatMap(({ held }) => held.map((resource) => resource.id)),
  )
  const toolOf = new Map(
    tools.map((tool) => [
      tool.key,
      group.rows.find((resource) => resource.id === tool.resourceId),
    ]),
  )
  for (const resource of toolOf.values()) if (resource) shown.add(resource.id)
  const rest = sorted(
    placed(group.rows.filter((resource) => !shown.has(resource.id))),
  )
  const writable = new Set(machine?.writable ?? [])
  const folders = shared.length > 0 || rest.folders.length > 0

  return (
    <Modal.Root opened onClose={onClose} size={760} radius="lg">
      <Modal.Overlay />
      <Modal.Content
        data-away={away}
        style={{ '--state': state?.tone } as CSSProperties}
      >
        <Modal.Header className="machine-dialog-head">
          <div className="machine-head">
            <span className="machine-icon">
              {place.local ? (
                <IconServer size={20} />
              ) : (
                <MachineIcon
                  os={machine?.os}
                  system={machine?.system}
                  kind={machine?.kind}
                />
              )}
            </span>

            <div className="machine-name">
              <Modal.Title className="machine-title">{place.name}</Modal.Title>
              <div className="machine-sub">
                {resource ? system(resource) : 'Where xixo runs'}
              </div>
            </div>

            {state?.said && (
              <span
                className="machine-state"
                data-busy={state.busy}
                title={resource ? told(resource) : undefined}
              >
                {state.said}
              </span>
            )}

            <div className="machine-acts">
              {resource && (
                <More
                  resource={resource}
                  administrator={administrator}
                  putting={putting}
                  open={open}
                  onDetails={() => setOpen((held) => !held)}
                  acts={acts}
                  rollout={rollout}
                />
              )}
              <Modal.CloseButton aria-label={`Close ${place.name}`} />
            </div>
          </div>
        </Modal.Header>

        <Modal.Body className="machine-dialog-body">
          {said.length > 0 && (
            <p className="machine-facts">{said.join(' · ')}</p>
          )}

          {attention(group).map((line) => (
            <div key={line} className="rrow-notice">
              {line}
            </div>
          ))}

          {open && resource && <Details resource={resource} acts={acts} />}

          {place.local && administrator && <ServerBuild />}

          {resource && heard && (
            <Plan
              resource={resource}
              administrator={administrator}
              onChanged={onChanged}
            />
          )}

          {resource && heard && (
            <Grouping label="Folders">
              {folders ? (
                <ul
                  className="machine-rows"
                  aria-label={`Folders ${resource.key} shares`}
                >
                  {shared.map(({ folder, held }) => {
                    const mode: Mode = writable.has(folder) ? 'write' : 'read'

                    return held.length > 0 ? (
                      held.map((folderResource) =>
                        row(
                          folderResource,
                          folderResource.space ? 'space' : mode,
                        ),
                      )
                    ) : (
                      <Unheld key={folder} folder={folder} mode={mode} />
                    )
                  })}
                  {rest.folders.map((resource) => row(resource))}
                </ul>
              ) : (
                <p className="machine-shares-none">
                  {resource.key === LOCAL
                    ? 'Shares no folders yet.'
                    : 'Shares no folders yet. Run the link-up command on the machine again with the folders to share.'}
                </p>
              )}
            </Grouping>
          )}

          {!resource && rest.folders.length > 0 && (
            <Grouping label="Folders">
              <ul className="machine-rows">
                {rest.folders.map((resource) => row(resource))}
              </ul>
            </Grouping>
          )}

          {rest.storage.length > 0 && (
            <Grouping label="Storage">
              <ul className="machine-rows">
                {rest.storage.map((resource) => row(resource))}
              </ul>
            </Grouping>
          )}

          {rest.models.length > 0 && (
            <Grouping label="Models">
              <ul className="machine-rows">
                {rest.models.map((resource) => row(resource))}
              </ul>
            </Grouping>
          )}

          {rest.repositories.length > 0 && (
            <Grouping label="Repositories">
              <ul className="machine-rows">
                {rest.repositories.map((resource) => row(resource))}
              </ul>
            </Grouping>
          )}

          {tools.length > 0 && (
            <Grouping label="Built in">
              <ul className="machine-rows" aria-label="Built-in tools">
                {tools.map((tool) => {
                  const resource = toolOf.get(tool.key)

                  return (
                    <BuiltIn
                      key={tool.key}
                      tool={tool}
                      locked={!administrator}
                      onChanged={onChanged}
                      more={
                        resource && (
                          <ToolMore
                            resource={resource}
                            administrator={administrator}
                            acts={acts}
                          />
                        )
                      }
                    />
                  )
                })}
              </ul>
            </Grouping>
          )}

          {rest.agents.length > 0 && (
            <Grouping label="For agents">
              <ul className="machine-rows">
                {rest.agents.map((resource) => row(resource))}
              </ul>
            </Grouping>
          )}

          {addable && (
            <button type="button" className="machine-add" onClick={onAdd}>
              <IconPlus size={15} />
              Add to {place.name}
            </button>
          )}
        </Modal.Body>
      </Modal.Content>
    </Modal.Root>
  )
}

function ToolMore({
  resource,
  administrator,
  acts,
}: {
  resource: Resource
  administrator: boolean
  acts: Acts
}) {
  return (
    <More
      resource={resource}
      administrator={administrator}
      putting={false}
      compact
      open={false}
      acts={acts}
    />
  )
}

function Grouping({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="machine-group">
      <span className="label">{label}</span>
      {children}
    </div>
  )
}

function Unheld({ folder, mode }: { folder: string; mode: Mode }) {
  return (
    <li className="rrow">
      <span className="rrow-icon">
        <IconFolder size={17} />
      </span>
      <div className="rrow-main">
        <div className="rrow-says">
          <span className="mono">{folder}</span>
          {' · '}
          <span
            className="machine-shared-mode"
            data-writable={mode === 'write'}
          >
            {MODES[mode]}
          </span>
        </div>
      </div>
    </li>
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
    <Grouping label="Plan">
      <ul className="plan-grid" aria-label="What xixo does with it">
        {lines.map((line) => {
          const on = line.possible && line.on

          return (
            <li
              key={line.key}
              className="plan-row"
              data-possible={line.possible}
              data-on={on}
            >
              <span className="plan-key">
                {PLAN_KEYS[line.key] ?? line.key}
              </span>
              <div className="plan-main">
                <div className="plan-says">{line.says}</div>
                {line.why && <div className="plan-why">{line.why}</div>}
              </div>
              {administrator && machine.linked ? (
                <Switch
                  size="xs"
                  aria-label={line.says}
                  checked={on}
                  disabled={!line.possible || switching === line.key}
                  onChange={(event) => flip(line, event.currentTarget.checked)}
                />
              ) : (
                <span className="plan-state">
                  {line.possible ? (on ? 'on' : 'off') : 'not possible'}
                </span>
              )}
            </li>
          )
        })}
      </ul>
    </Grouping>
  )
}

function ResourceRow({
  resource,
  mode,
  through,
  away,
  landed,
  landedRef,
  putting,
  administrator,
  acts,
}: {
  resource: Resource
  mode: Mode | null
  through: string | null
  away: boolean
  landed: boolean
  landedRef?: RefObject<HTMLElement | null>
  putting: boolean
  administrator: boolean
  acts: Acts
}) {
  const [open, setOpen] = useState(false)
  const Glyph = glyphFor(resource.type)
  const state = status(resource)
  const problem =
    resource.checkError && !resource.checking && !resource.offline && !away
      ? humane(resource.checkError)
      : null
  const wrong = state.wrong && !away
  const folder =
    resource.type === 'filesystem' ? `${resource.settings.folder ?? ''}` : null
  const counted = resource.capabilities.includes('storage')

  return (
    <li
      ref={(node) => {
        if (!landedRef) return
        landedRef.current = node
        node?.scrollIntoView?.({ block: 'center' })
      }}
      id={`resource-${resource.id}`}
      className="rrow"
      data-landed={landed}
      data-failing={wrong}
      style={{ '--state': state.tone } as CSSProperties}
    >
      <span className="rrow-icon">
        <Glyph size={17} />
      </span>

      <div className="rrow-main">
        <div className="rrow-name">
          <h3>{named(resource)}</h3>
          {resource.defaultStorage && (
            <span className="rrow-badge">
              <IconStar size={11} /> drops land here
            </span>
          )}
          {resource.defaultInference && (
            <span className="rrow-badge">
              <IconSparkles size={11} /> answers questions
            </span>
          )}
          {resource.defaultLargeFiles && (
            <span className="rrow-badge">
              <IconServer size={11} /> big files land here
            </span>
          )}
          {resource.personal && (
            <span className="rrow-badge" data-plain="true">
              <IconLock size={11} /> only you
            </span>
          )}
          {resource.forOperators && (
            <span className="rrow-badge" data-plain="true">
              <IconLock size={11} /> only its operators
            </span>
          )}
        </div>
        <div className="rrow-says">
          {resource.cloneUrl && (
            <span className="mono rrow-clone">{resource.cloneUrl}</span>
          )}
          {folder === null &&
            !resource.cloneUrl &&
            [
              does(resource),
              counted ? plural(resource.itemsCount, 'item') : null,
              through ? `through ${through}` : null,
            ]
              .filter(Boolean)
              .join(' · ')}
          {folder !== null && (
            <>
              <span className="mono">{folder}</span>
              {counted && ` · ${plural(resource.itemsCount, 'item')}`}
              {mode && (
                <>
                  {' · '}
                  <span
                    className="machine-shared-mode"
                    data-writable={mode !== 'read'}
                  >
                    {MODES[mode]}
                  </span>
                </>
              )}
            </>
          )}
        </div>
      </div>

      {state.said && (wrong || state.busy || resource.offline) && (
        <span
          className="rrow-state"
          data-busy={state.busy}
          title={told(resource)}
        >
          {state.said}
        </span>
      )}

      <div className="rrow-acts">
        {resource.archivedAt ? (
          resource.manageable && (
            <>
              <Button
                size="compact-sm"
                variant="subtle"
                color="red"
                leftSection={<IconTrash size={14} />}
                disabled={putting}
                onClick={() => acts.remove(resource)}
              >
                Delete
              </Button>
              <Button
                size="compact-sm"
                variant="default"
                leftSection={<IconArchiveOff size={14} />}
                loading={putting}
                onClick={() => acts.putAway(resource, false)}
              >
                Put back
              </Button>
            </>
          )
        ) : (
          <>
            {resource.cloneUrl && (
              <CopyButton value={resource.cloneUrl}>
                {({ copied, copy }) => (
                  <Button
                    size="compact-sm"
                    variant="default"
                    onClick={copy}
                    aria-label={`Copy the clone address of ${named(resource)}`}
                  >
                    {copied ? 'Copied' : 'Copy'}
                  </Button>
                )}
              </CopyButton>
            )}
            {resource.manageable &&
              resource.delegated &&
              resource.needsConnect &&
              resource.connectUrl && (
                <Button
                  component="a"
                  href={resource.connectUrl}
                  size="compact-sm"
                  color="brand"
                  leftSection={<IconPlugConnected size={14} />}
                >
                  {resource.connectedBy ? 'Reconnect' : 'Connect'}
                </Button>
              )}
            <More
              resource={resource}
              administrator={administrator}
              putting={putting}
              compact
              open={open}
              onDetails={() => setOpen((held) => !held)}
              acts={acts}
            />
          </>
        )}
      </div>

      {problem && <div className="rrow-error">{problem}</div>}

      {resource.emptiedAt && (
        <div className="rrow-error">
          The sync {ago(resource.emptiedAt)} found nothing here, so its items
          stay until a sync finds files again
        </div>
      )}

      {open && <Details resource={resource} acts={acts} />}
    </li>
  )
}

function More({
  resource,
  administrator,
  putting,
  compact = false,
  open,
  onDetails,
  acts,
  rollout,
}: {
  resource: Resource
  administrator: boolean
  putting: boolean
  compact?: boolean
  open: boolean
  onDetails?: () => void
  acts: Acts
  rollout?: Rollout | null
}) {
  const machine = resource.type === MACHINE ? resource.machine : null
  const steers = Boolean(administrator && machine && steerable(machine))

  return (
    <>
      {onDetails && (
        <button
          type="button"
          className="rrow-more"
          aria-expanded={open}
          aria-label={`Details of ${resource.key}`}
          onClick={onDetails}
        >
          {compact ? null : 'Details'}
          <IconChevronDown size={14} data-open={open} />
        </button>
      )}
      <Menu position="bottom-end" width={220}>
        <Menu.Target>
          <ActionIcon
            size={30}
            variant="subtle"
            color="gray"
            aria-label={`More for ${resource.key}`}
          >
            <IconDots size={16} />
          </ActionIcon>
        </Menu.Target>
        <Menu.Dropdown>
          {resource.syncable && (
            <Menu.Item
              leftSection={<IconRefresh size={15} />}
              disabled={resource.syncing}
              onClick={() => acts.sync(resource)}
            >
              Sync now
            </Menu.Item>
          )}
          <Menu.Item
            leftSection={<IconCheck size={15} />}
            onClick={() => acts.check(resource)}
          >
            Check
          </Menu.Item>
          <Menu.Item
            leftSection={<IconHistory size={15} />}
            onClick={() => acts.history(resource)}
          >
            What it has done
          </Menu.Item>
          {steers && machine && (
            <>
              <Menu.Divider />
              {canUpdateNow(machine) && (
                <Menu.Item
                  leftSection={<IconRefresh size={15} />}
                  onClick={() => acts.steer(resource, 'update_now')}
                >
                  Update xixo link now
                </Menu.Item>
              )}
              {canGoFirst(machine, rollout) && (
                <Menu.Item
                  leftSection={<IconArrowUpRight size={15} />}
                  onClick={() => acts.steer(resource, 'first')}
                >
                  Update it first
                </Menu.Item>
              )}
              <Menu.Item
                leftSection={<IconArrowBackUp size={15} />}
                onClick={() => acts.steer(resource, 'roll_back')}
              >
                Roll xixo link back…
              </Menu.Item>
            </>
          )}
          {resource.movable && (
            <Menu.Item
              leftSection={<IconArrowsMove size={15} />}
              onClick={() => acts.move(resource)}
            >
              Move files…
            </Menu.Item>
          )}
          {(resource.space ||
            (administrator &&
              (resource.spacePossible || resource.copyable))) && (
            <Menu.Item
              leftSection={<IconSparkles size={15} />}
              onClick={() => acts.organize(resource)}
            >
              Organize…
            </Menu.Item>
          )}
          {resource.manageable &&
            resource.delegated &&
            !resource.needsConnect &&
            resource.connectUrl && (
              <Menu.Item
                component="a"
                href={resource.connectUrl}
                leftSection={<IconPlugConnected size={15} />}
              >
                Connect again
              </Menu.Item>
            )}
          {resource.manageable && (
            <>
              {administrator && resource.capabilities.includes('storage') && (
                <Menu.Item
                  disabled={resource.defaultStorage}
                  leftSection={<IconStar size={15} />}
                  onClick={() => acts.takeDrops(resource)}
                >
                  Take drops
                </Menu.Item>
              )}
              {administrator && resource.capabilities.includes('storage') && (
                <Menu.Item
                  disabled={resource.defaultLargeFiles}
                  leftSection={<IconServer size={15} />}
                  onClick={() => acts.takeBig(resource)}
                >
                  Take big files
                </Menu.Item>
              )}
              {administrator && resource.capabilities.includes('inference') && (
                <Menu.Item
                  disabled={resource.defaultInference}
                  leftSection={<IconSparkles size={15} />}
                  onClick={() => acts.takeQuestions(resource)}
                >
                  Take questions
                </Menu.Item>
              )}
              {resource.changeable && (
                <Menu.Item
                  leftSection={<IconPencil size={15} />}
                  onClick={() => acts.change(resource)}
                >
                  Change
                </Menu.Item>
              )}
              {administrator &&
                resource.type === 'filesystem' &&
                (resource.movable || resource.copyable) && (
                  <Menu.Item
                    leftSection={<IconPencil size={15} />}
                    onClick={() => acts.share(resource, !resource.movable)}
                  >
                    {resource.movable ? 'Share read only' : 'Take files'}
                  </Menu.Item>
                )}
              {administrator &&
                resource.type === 'filesystem' &&
                !resource.personal && (
                  <Menu.Item
                    leftSection={
                      resource.forOperators ? (
                        <IconUsers size={15} />
                      ) : (
                        <IconLock size={15} />
                      )
                    }
                    onClick={() => acts.showTo(resource, resource.forOperators)}
                  >
                    {resource.forOperators
                      ? 'Show to everyone'
                      : 'Keep for its operators'}
                  </Menu.Item>
                )}
              <Menu.Divider />
              <Menu.Item
                leftSection={<IconArchive size={15} />}
                disabled={putting}
                onClick={() => acts.putAway(resource, true)}
              >
                Put away
              </Menu.Item>
            </>
          )}
        </Menu.Dropdown>
      </Menu>
    </>
  )
}

function Details({ resource, acts }: { resource: Resource; acts: Acts }) {
  const machine = resource.machine
  const rows: [string, ReactNode][] = [
    [
      'Key',
      <span key="key" className="mono">
        {resource.key}
      </span>,
    ],
    [
      'Type',
      <span key="type" className="mono">
        {resource.type}
      </span>,
    ],
    ...(resource.via && resource.type !== MACHINE
      ? ([['Reached through', resource.via]] as [string, ReactNode][])
      : []),
    ['Does', resource.capabilities.join(', ') || 'nothing on its own'],
  ]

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
    <dl className="rdetails">
      {rows.map(([term, value]) => (
        <div key={term}>
          <dt>{term}</dt>
          <dd>{value}</dd>
        </div>
      ))}
    </dl>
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
