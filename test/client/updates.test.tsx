import { screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, test } from 'vitest'
import { Resources } from '../../app/javascript/components/Resources'
import { fakeClient, show } from './support/screen'

const reported = (overrides: Record<string, unknown> = {}) => ({
  manual: false,
  channel: 'main',
  paused: false,
  checkedAt: new Date(Date.now() - 3 * 60_000).toISOString(),
  migrationNote: null,
  rollbackNote: null,
  updater: null,
  images: [
    {
      name: 'xixo',
      current: `sha256:${'a'.repeat(64)}`,
      previous: `sha256:${'b'.repeat(64)}`,
      created: new Date(Date.now() - 2 * 3600_000).toISOString(),
      revision: 'c589ffe682d3497df159d3615be691387ebea7d9',
      version: 'main',
      target: null,
      containers: [
        {
          name: 'xixo-xixo-1',
          service: 'xixo',
          state: 'running',
          health: 'healthy',
          stale: false,
        },
      ],
    },
    {
      name: 'xixo-link',
      current: `sha256:${'c'.repeat(64)}`,
      previous: null,
      created: null,
      revision: null,
      version: null,
      target: `sha256:${'d'.repeat(64)}`,
      containers: [],
    },
  ],
  events: [
    {
      at: new Date(Date.now() - 60_000).toISOString(),
      action: 'refuse',
      kind: 'xixo',
      digest: null,
      error: 'carries no attestation from xixo/xixo',
      by: null,
      channel: null,
    },
  ],
  ...overrides,
})

const machine = (overrides: Record<string, unknown> = {}) => ({
  hostname: 'studio',
  os: 'darwin',
  system: null,
  model: null,
  kind: null,
  version: '0.4.0',
  release: '0.5.0',
  current: false,
  updates: true,
  updatesItself: true,
  updateState: 'waiting',
  lastUpdatedAt: null,
  lastRollback: null,
  lastRollbackAt: null,
  connected: true,
  seenAt: new Date().toISOString(),
  uptime: 90000,
  carried: 0,
  folders: [],
  spaces: [],
  extractors: ['pdf', 'text'],
  unread: [],
  writable: [],
  heldBack: [],
  lends: false,
  tools: [],
  warnings: [],
  arch: 'arm64',
  battery: false,
  gpus: [],
  plan: [],
  waiting: [],
  linked: true,
  services: [],
  parts: [],
  memoryTotal: null,
  memoryAvailable: null,
  disks: [],
  ...overrides,
})

const resource = (overrides: Record<string, unknown>) => ({
  id: '1',
  type: 'machine',
  key: 'studio',
  name: 'Studio',
  capabilities: ['transport'],
  itemsCount: 0,
  defaultStorage: false,
  defaultInference: false,
  syncInterval: null,
  nextSyncAt: null,
  syncedAt: null,
  syncing: false,
  syncable: false,
  checkedAt: null,
  checkError: null,
  sight: null,
  healthy: true,
  checking: false,
  offline: false,
  offlineHost: null,
  offlineLastSeenAt: null,
  emptiedAt: null,
  archivedAt: null,
  settings: {},
  heldCredentials: [],
  changeable: false,
  manageable: true,
  personal: false,
  forOperators: false,
  delegated: false,
  needsConnect: false,
  connectedBy: null,
  connectUrl: null,
  via: null,
  routable: true,
  machineId: null,
  movable: false,
  space: false,
  spacePossible: false,
  charter: null,
  ...overrides,
})

const hub = resource({
  id: '1',
  key: 'local',
  name: 'Hub',
  machine: machine({
    hostname: 'xixo',
    os: 'linux',
    version: '0.5.0',
    current: true,
    updatesItself: false,
    updateState: 'server',
  }),
})

const box = resource({
  id: '3',
  key: 'box',
  name: 'Box',
  machine: machine({
    hostname: 'box',
    os: 'linux',
    version: '0.5.0',
    current: true,
    updateState: 'current',
    lastUpdatedAt: new Date(Date.now() - 12 * 60_000).toISOString(),
  }),
})

const studio = resource({
  id: '7',
  key: 'studio',
  name: 'Studio',
  machine: machine({ updateState: 'updating' }),
})

const attic = resource({
  id: '9',
  key: 'attic',
  name: 'Attic',
  machine: machine({
    hostname: 'attic',
    os: 'linux',
    version: '0.3.0',
    updateState: 'waiting',
    lastRollback: 'xixo link could not update to 0.4.0: it did not connect',
    lastRollbackAt: new Date(Date.now() - 3 * 86_400_000).toISOString(),
  }),
})

const linked = (overrides: Record<string, unknown> = {}) => ({
  release: '0.5.0',
  protocol: 1,
  rollout: {
    release: 'f'.repeat(64),
    version: '0.5.0',
    serial: 50,
    phase: 'first',
    startedAt: new Date(Date.now() - 40 * 60_000).toISOString(),
    phaseAt: new Date(Date.now() - 20 * 60_000).toISOString(),
    heldReason: null,
    serverHealthyFor: 900,
    firstHealthyFor: 1800,
    firstMachines: [
      {
        os: 'linux',
        arrivedAt: new Date(Date.now() - 12 * 60_000).toISOString(),
        picked: false,
        resource: { id: '3', key: 'box', name: 'Box' },
      },
      {
        os: 'darwin',
        arrivedAt: null,
        picked: true,
        resource: { id: '7', key: 'studio', name: 'Studio' },
      },
    ],
  },
  machines: [],
  ...overrides,
})

function updates(serverUpdates: unknown, linkUpdates: unknown = null) {
  const { client, asked } = fakeClient({
    Resources: () => ({
      administrator: true,
      waitingForMachines: [],
      linkUp: null,
      resources: [hub, box, studio, attic],
    }),
    LinkRequests: () => ({ linkRequests: [] }),
    ServerUpdates: () => ({ serverUpdates }),
    LinkUpdates: () => ({ administrator: true, linkUpdates }),
    Organizers: () => ({ organizers: [] }),
    RequestServerUpdate: () => ({
      requestServerUpdate: { serverUpdates: { manual: false } },
    }),
    RequestMachineUpdate: () => ({
      requestMachineUpdate: { linkUpdates: { protocol: 1 } },
    }),
  })

  show(<Resources />, client, '/settings/resources')

  return asked
}

const requests = (asked: { name: string; variables: unknown }[]) =>
  asked
    .filter((ask) => ask.name === 'RequestServerUpdate')
    .map((ask) => ask.variables)

const open = async (name: string) => {
  await userEvent.click(await screen.findByRole('button', { name }))
  return screen.findByRole('dialog', { name })
}

const close = (name: string) =>
  userEvent.click(screen.getByRole('button', { name: `Close ${name}` }))

const server = () => open('Hub')

describe('server updates in the server dialog', () => {
  test('the card says what the server follows, and opens what each image runs and what the updater did', async () => {
    updates(reported())

    const card = await server()
    expect(
      await within(card).findByText('Following every push to main'),
    ).toBeTruthy()
    expect(within(card).getByText('Checked 3m ago.')).toBeTruthy()

    await userEvent.click(
      within(card).getByRole('button', {
        name: 'What runs, and what the updater did',
      }),
    )
    expect(
      within(card).getByText(/Commit c589ffe6, built 2h ago · xixo healthy/),
    ).toBeTruthy()
    expect(within(card).getByText('Up to date')).toBeTruthy()
    expect(within(card).getByText(`Updating to ${'d'.repeat(12)}`)).toBeTruthy()
    expect(within(card).getByText('Refused xixo')).toBeTruthy()
    expect(
      within(card).getByText('carries no attestation from xixo/xixo'),
    ).toBeTruthy()
  })

  test('update now, pause, and a channel choice are asked of the updater', async () => {
    const asked = updates(reported())

    const card = await server()
    await userEvent.click(
      await within(card).findByRole('button', { name: 'Update now' }),
    )
    await userEvent.click(
      within(card).getByRole('button', { name: 'Pause updates' }),
    )
    await userEvent.click(
      within(card).getByRole('button', { name: 'Releases' }),
    )

    expect(requests(asked)).toEqual([
      { action: 'update_now', channel: undefined },
      { action: 'pause', channel: undefined },
      { action: 'channel', channel: 'releases' },
    ])
  })

  test('a rollback asks first', async () => {
    const asked = updates(reported())

    const card = await server()
    await userEvent.click(
      await within(card).findByRole('button', { name: 'Roll back' }),
    )
    expect(requests(asked)).toEqual([])

    expect(
      await screen.findByText(/A rollback does not undo a migration/),
    ).toBeTruthy()
    const buttons = screen.getAllByRole('button', { name: 'Roll back' })
    await userEvent.click(buttons[buttons.length - 1])

    expect(requests(asked)).toEqual([
      { action: 'roll_back', channel: undefined },
    ])
  })

  test('a rollback across a migration says what the database keeps', async () => {
    updates(
      reported({
        migrationNote:
          'The database holds 2 migrations from 0.5.0 that this build does not have. A release adds to the database and removes one release later, so this build runs on it.',
        rollbackNote:
          'Rolling back to 0.4.0 keeps the 2 migrations this build added. 0.4.0 runs on them, because a release only adds to the database.',
      }),
    )

    const card = await server()
    expect(
      await within(card).findByText(/holds 2 migrations from 0\.5\.0/),
    ).toBeTruthy()
    await userEvent.click(
      within(card).getByRole('button', { name: 'Roll back' }),
    )
    expect(
      await screen.findByText(/keeps the 2 migrations this build added/),
    ).toBeTruthy()
  })

  test('a paused server offers resume and no update now', async () => {
    updates(reported({ paused: true }))

    const card = await server()
    expect(await within(card).findByText('Updates are paused')).toBeTruthy()
    expect(
      within(card).getByRole('button', { name: 'Resume updates' }),
    ).toBeTruthy()
    expect(
      within(card)
        .getByRole('button', { name: 'Update now' })
        .hasAttribute('disabled'),
    ).toBe(true)
  })

  test('a newer signed updater is named, with how to take it', async () => {
    updates(
      reported({
        updater: {
          version: '0.6.1+ca2c19b',
          newest: '0.6.2',
          newestRevision: 'f6fc80a10797420216bd5dfa482a0ee56bbcf227',
          newestCreated: new Date(Date.now() - 3600_000).toISOString(),
          behind: true,
        },
      }),
    )

    const card = await server()
    await userEvent.click(
      await within(card).findByRole('button', {
        name: 'What runs, and what the updater did',
      }),
    )
    expect(within(card).getByText('xixo-updater')).toBeTruthy()
    expect(
      within(card).getByText(/0\.6\.1\+ca2c19b · 0\.6\.2 built 1h ago/),
    ).toBeTruthy()
    expect(within(card).getByText('0.6.2 is newer')).toBeTruthy()
    expect(
      within(card).getByText(/The updater does not update itself/),
    ).toBeTruthy()
  })

  test('a server with no updater says its updates are manual', async () => {
    updates(reported({ manual: true, images: [], events: [] }))

    const card = await server()
    expect(
      await within(card).findByText('Updates are manual on this server'),
    ).toBeTruthy()
  })

  test('a server whose updates its operator runs shows nothing', async () => {
    updates(null, linked())

    const card = await server()
    expect(
      await within(card).findByText(
        /xixo link 0\.5\.0, updated with the server/,
      ),
    ).toBeTruthy()
    expect(within(card).queryByText(/Following/)).toBeNull()
  })
})

const machineRequests = (asked: { name: string; variables: unknown }[]) =>
  asked
    .filter((ask) => ask.name === 'RequestMachineUpdate')
    .map((ask) => ask.variables)

describe('machine updates on the machine tiles', () => {
  test('the line above the cards says where the rollout is, and each card where its machine stands', async () => {
    updates(null, linked())

    const fleet = await screen.findByRole('region', { name: 'Machine updates' })
    expect(within(fleet).getByText('xixo ships xixo link 0.5.0')).toBeTruthy()
    expect(
      within(fleet).getByText(
        'Box has been on 0.5.0 for 12 minutes. Waiting for Studio to update, the first Mac. Everyone follows once the first machines have stayed connected for 30 minutes.',
      ),
    ).toBeTruthy()

    const box = screen.getByRole('region', { name: 'Box' })
    expect(
      within(box).getByText(/xixo link 0\.5\.0, up to date\. Updated 12m ago/),
    ).toBeTruthy()
    const studio = screen.getByRole('region', { name: 'Studio' })
    expect(
      within(studio).getByText(/xixo link 0\.4\.0, updating to 0\.5\.0/),
    ).toBeTruthy()
    const attic = screen.getByRole('region', { name: 'Attic' })
    expect(
      within(attic).getByText(/xixo link 0\.3\.0, waiting for the rollout/),
    ).toBeTruthy()
    expect(
      within(attic).getByText(
        /could not update to 0\.4\.0: it did not connect, 3d ago/,
      ),
    ).toBeTruthy()
  })

  test('an administrator steers a machine from its menu and the rollout from the line', async () => {
    const asked = updates(null, linked())

    await screen.findByRole('region', { name: 'Machine updates' })
    await open('Studio')
    await userEvent.click(
      screen.getByRole('button', { name: 'More for studio' }),
    )
    await userEvent.click(
      screen.getByRole('menuitem', { name: 'Update xixo link now' }),
    )
    await close('Studio')
    await open('Attic')
    await userEvent.click(
      screen.getByRole('button', { name: 'More for attic' }),
    )
    await userEvent.click(
      screen.getByRole('menuitem', { name: 'Update it first' }),
    )
    await close('Attic')
    await userEvent.click(
      screen.getByRole('button', { name: 'Pause machine updates' }),
    )

    expect(machineRequests(asked)).toEqual([
      { id: '7', action: 'update_now' },
      { id: '9', action: 'first' },
      { id: undefined, action: 'pause' },
    ])

    await open('Hub')
    await userEvent.click(
      screen.getByRole('button', { name: 'More for local' }),
    )
    expect(
      screen.queryByRole('menuitem', { name: /Roll xixo link back/ }),
    ).toBeNull()
  })

  test('rolling a machine back asks first', async () => {
    const asked = updates(null, linked())

    await screen.findByRole('region', { name: 'Machine updates' })
    await open('Box')
    await userEvent.click(screen.getByRole('button', { name: 'More for box' }))
    await userEvent.click(
      screen.getByRole('menuitem', { name: 'Roll xixo link back…' }),
    )
    expect(machineRequests(asked)).toEqual([])

    expect(await screen.findByText('Roll back Box?')).toBeTruthy()
    await userEvent.click(screen.getByRole('button', { name: 'Roll back' }))

    expect(machineRequests(asked)).toEqual([{ id: '3', action: 'roll_back' }])
  })

  test('a held rollout says why', async () => {
    updates(
      null,
      linked({
        rollout: {
          ...linked().rollout,
          phase: 'held',
          heldReason: 'Box went back to 0.4.0: it did not connect',
        },
      }),
    )

    expect(
      await screen.findByText(
        'Stopped: Box went back to 0.4.0: it did not connect.',
      ),
    ).toBeTruthy()
  })

  test('someone who is not an administrator sees no fleet line', async () => {
    updates(null, null)

    await screen.findByRole('region', { name: 'Hub' })
    expect(screen.queryByRole('region', { name: 'Machine updates' })).toBeNull()
  })
})
