import { screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, test } from 'vitest'
import { Resources } from '../../app/javascript/components/Resources'
import { fakeClient, show } from './support/screen'

const QUIET = {
  LinkRequests: () => ({ linkRequests: [] }),
  LinkUpdates: () => ({ administrator: true, linkUpdates: null }),
  ServerBuild: () => ({ serverBuild: null }),
  Organizers: () => ({ organizers: [] }),
  Setup: () => ({ setup: { defaults: [], maySwitchDefaults: true } }),
}

const kind = (overrides: Record<string, unknown>) => ({
  type: 'weather',
  label: 'Weather',
  blurb: 'The forecast.',
  names: 'A name for it',
  delegated: false,
  syncs: false,
  routable: false,
  addressedBy: null,
  fields: [{ name: 'units', label: 'Units', kind: 'string', required: false }],
  ...overrides,
})

const resource = (overrides: Record<string, unknown>) => ({
  id: '1',
  type: 'database',
  key: 'household',
  name: 'Household',
  capabilities: ['storage'],
  itemsCount: 4,
  defaultStorage: true,
  defaultInference: false,
  syncInterval: null,
  nextSyncAt: null,
  syncedAt: null,
  syncing: false,
  syncable: false,
  checkedAt: null,
  checkError: null,
  healthy: true,
  checking: false,
  offline: false,
  offlineHost: null,
  offlineLastSeenAt: null,
  emptiedAt: null,
  archivedAt: null,
  settings: {},
  heldCredentials: [],
  changeable: true,
  manageable: false,
  personal: false,
  forOperators: false,
  delegated: false,
  needsConnect: false,
  connectedBy: null,
  connectUrl: null,
  via: null,
  routable: true,
  ...overrides,
})

const household = resource({})
const notes = resource({
  id: '2',
  key: 'adas-notes',
  name: "Ada's notes",
  manageable: true,
  personal: true,
  defaultStorage: false,
})

const machineSaid = (overrides: Record<string, unknown>) => ({
  hostname: 'xixo',
  version: '0.4.0',
  release: '0.4.0',
  current: true,
  updates: true,
  updatesItself: false,
  updateState: 'current',
  lastUpdatedAt: null,
  lastRollback: null,
  lastRollbackAt: null,
  connected: true,
  seenAt: new Date().toISOString(),
  uptime: 90000,
  carried: 0,
  folders: [],
  extractors: ['pdf', 'text'],
  unread: [],
  writable: [],
  heldBack: [],
  lends: false,
  tools: [],
  warnings: [],
  os: 'linux',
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

const local = resource({
  id: '9',
  type: 'machine',
  key: 'local',
  name: 'xixo server',
  capabilities: ['transport'],
  defaultStorage: false,
  changeable: false,
  machine: machineSaid({
    folders: ['/data/files'],
    services: [{ kind: 'ollama', port: 11434 }],
  }),
})

const studio = resource({
  id: '7',
  type: 'machine',
  key: 'studio',
  name: 'Studio',
  capabilities: ['transport'],
  defaultStorage: false,
  manageable: true,
  machine: machineSaid({
    hostname: 'studio',
    os: 'darwin',
    folders: ['/srv/media', '/srv/photos'],
    services: [{ kind: 'ollama', port: 11434 }],
    plan: [
      {
        key: 'catalog',
        says: 'Catalog media and photos.',
        why: null,
        on: true,
        possible: true,
      },
      {
        key: 'extract',
        says: 'Extract text from documents, and from files other machines lend it.',
        why: 'It reads PDFs and text.',
        on: true,
        possible: true,
      },
      {
        key: 'models',
        says: 'Use the Ollama already running on it.',
        why: 'It answers on port 11434.',
        on: true,
        possible: true,
      },
    ],
  }),
})

const open = async (name: string) => {
  await userEvent.click(await screen.findByRole('button', { name }))
  return screen.findByRole('dialog', { name })
}

const close = (name: string) =>
  userEvent.click(screen.getByRole('button', { name: `Close ${name}` }))

function resources(administrator: boolean) {
  return fakeClient({
    ...QUIET,
    Resources: () => ({ administrator, resources: [household, notes] }),
    Runs: () => ({ runs: { nodes: [], hasMore: false, nextCursor: null } }),
  })
}

describe('Resources', () => {
  test('a member is told who changes shared places, and manages only their own', async () => {
    show(<Resources />, resources(false).client, '/settings/resources')

    expect(
      await screen.findByText(
        'Places everyone shares are changed by an administrator.',
      ),
    ).toBeTruthy()

    await open('xixo server')
    await userEvent.click(
      screen.getByRole('button', { name: 'More for household' }),
    )
    expect(screen.queryByRole('menuitem', { name: 'Put away' })).toBeNull()
    expect(screen.queryByRole('menuitem', { name: 'Take drops' })).toBeNull()

    await userEvent.keyboard('{Escape}')
    await userEvent.click(
      screen.getByRole('button', { name: 'More for adas-notes' }),
    )
    expect(
      await screen.findByRole('menuitem', { name: 'Put away' }),
    ).toBeTruthy()
    expect(screen.queryByRole('menuitem', { name: 'Take drops' })).toBeNull()
  })

  test('a folder whose last sync came back empty says its items stay', async () => {
    const emptied = resource({
      id: '3',
      type: 'filesystem',
      key: 'media',
      emptiedAt: new Date().toISOString(),
    })
    const { client } = fakeClient({
      ...QUIET,
      Resources: () => ({ administrator: true, resources: [emptied] }),
      Runs: () => ({ runs: { nodes: [], hasMore: false, nextCursor: null } }),
    })

    show(<Resources />, client, '/settings/resources')

    await open('xixo server')
    expect(
      await screen.findByText(/found nothing here, so its items stay/),
    ).toBeTruthy()
  })

  test('an administrator sees no such notice', async () => {
    show(<Resources />, resources(true).client, '/settings/resources')

    await open('xixo server')
    expect(
      await screen.findByRole('heading', { name: 'Household' }),
    ).toBeTruthy()
    expect(
      screen.queryByText(
        'Places everyone shares are changed by an administrator.',
      ),
    ).toBeNull()
  })

  test('What it has done opens the runs of that resource', async () => {
    const { client, asked } = resources(false)

    show(<Resources />, client, '/settings/resources')

    await open('xixo server')
    await userEvent.click(
      await screen.findByRole('button', { name: 'More for household' }),
    )
    await userEvent.click(
      await screen.findByRole('menuitem', { name: 'What it has done' }),
    )

    const dialog = await screen.findByRole('dialog', {
      name: 'What household has done',
    })
    expect(
      await within(dialog).findByText(/Nothing has run here yet/),
    ).toBeTruthy()
    expect(asked.find((ask) => ask.name === 'Runs')?.variables).toMatchObject({
      resourceId: '1',
    })
  })

  test('the setup checklist opens straight onto Attach', async () => {
    const { client } = fakeClient({
      ...QUIET,
      Resources: () => ({ administrator: true, resources: [household] }),
      ResourceTypes: () => ({ resourceTypes: [] }),
    })

    show(<Resources />, client, '/settings/resources?attach=1')

    expect(await screen.findByRole('dialog')).toBeTruthy()
  })

  test('machines are the top level, and this server holds what lives nowhere else', async () => {
    const { client } = fakeClient({
      ...QUIET,
      Resources: () => ({
        administrator: true,
        resources: [household, local, studio],
      }),
    })

    show(<Resources />, client, '/settings/resources')

    const headings = (await screen.findAllByRole('heading', { level: 2 })).map(
      (heading) => heading.textContent,
    )
    expect(headings).toEqual(['xixo server', 'Studio', 'Organizers'])

    const tile = screen.getByRole('region', { name: 'xixo server' })
    expect(within(tile).getByText('Where xixo runs')).toBeTruthy()
    expect(within(tile).getByText('xixo link 0.4.0, up to date')).toBeTruthy()
    expect(within(tile).getByText('1 folder · Household')).toBeTruthy()
    expect(within(tile).queryByText('/data/files')).toBeNull()
    expect(screen.getByText(/Drops land in/).textContent).toBe(
      'Drops land in Household on xixo server',
    )

    const server = await open('xixo server')
    expect(
      within(server).getByText(
        'Reads every kind of file · xixo link 0.4.0, up to date',
      ),
    ).toBeTruthy()
    expect(within(server).getByText('Folders')).toBeTruthy()
    expect(within(server).getByText('/data/files')).toBeTruthy()
    expect(within(server).queryByText(/Found Ollama/)).toBeNull()
    expect(within(server).getByText('Storage')).toBeTruthy()
    expect(within(server).getByText('Household')).toBeTruthy()
    expect(within(server).getByText('drops land here')).toBeTruthy()
    expect(
      within(server).getByRole('button', { name: /Add to xixo server/ }),
    ).toBeTruthy()
  })

  test('a model server sits under the machine it is reached through, and anything else sits under this server', async () => {
    const ollama = resource({
      id: '20',
      type: 'openai-compatible',
      key: 'ollama-studio',
      name: 'Ollama',
      capabilities: ['inference'],
      defaultStorage: false,
      defaultInference: true,
      via: 'studio',
      machineId: '7',
      settings: { base_url: 'http://127.0.0.1:11434/v1' },
    })
    const hosted = resource({
      id: '21',
      type: 'openai-compatible',
      key: 'gpu',
      name: 'gpu',
      capabilities: ['inference'],
      defaultStorage: false,
      machineId: '9',
      settings: { base_url: 'http://gpu.example.test:8000/v1' },
    })
    const { client } = fakeClient({
      ...QUIET,
      Resources: () => ({
        administrator: true,
        resources: [local, studio, ollama, hosted],
      }),
    })

    show(<Resources />, client, '/settings/resources')

    const tile = await screen.findByRole('region', { name: 'Studio' })
    expect(within(tile).getByText('2 folders · Ollama')).toBeTruthy()

    const machine = await open('Studio')
    expect(
      within(machine).getByText('Models', { selector: '.label' }),
    ).toBeTruthy()
    expect(within(machine).getByText('Ollama')).toBeTruthy()
    expect(within(machine).getByText('answers questions')).toBeTruthy()
    expect(within(machine).queryByText(/Found Ollama/)).toBeNull()
    await close('Studio')

    const server = await open('xixo server')
    expect(within(server).getByText('A model server')).toBeTruthy()
    expect(screen.getByText(/Questions go to/).textContent).toBe(
      'Questions go to Ollama on Studio',
    )
  })

  test('adding to a machine says its folders join the catalog by themselves, and that a model server it found is added by the plan', async () => {
    const media = resource({
      id: '22',
      type: 'filesystem',
      key: 'media',
      defaultStorage: false,
      via: 'studio',
      machineId: '7',
      settings: { folder: '/srv/media' },
    })
    const { client, asked } = fakeClient({
      ...QUIET,
      Resources: () => ({
        administrator: true,
        resources: [local, studio, media],
      }),
      AttachResource: () => ({
        attachResource: {
          resource: {
            id: '30',
            type: 'openai-compatible',
            key: 'ollama-studio',
            name: 'Ollama on Studio',
          },
          checkError: null,
          connectUrl: null,
        },
      }),
    })

    show(<Resources />, client, '/settings/resources')

    await open('Studio')
    await userEvent.click(
      await screen.findByRole('button', { name: /Add to Studio/ }),
    )
    const dialog = await screen.findByRole('dialog', { name: 'Add to Studio' })
    expect(
      within(dialog).getByText(
        'Every folder Studio shares joins the catalog by itself.',
      ),
    ).toBeTruthy()
    expect(within(dialog).queryByText('/srv/photos')).toBeNull()
    expect(within(dialog).queryByText('Reached from here')).toBeNull()
    expect(
      within(dialog).getByText('port 11434, added when the plan runs models'),
    ).toBeTruthy()
    expect(within(dialog).queryByRole('button', { name: 'Add' })).toBeNull()
    expect(asked.find((ask) => ask.name === 'AttachResource')).toBeUndefined()
  })

  test('Add lists the kinds, marks what is already added, and starts linking up a machine', async () => {
    const weather = resource({
      id: '31',
      type: 'weather',
      key: 'weather',
      name: 'Weather',
      capabilities: ['weather'],
      defaultStorage: false,
    })
    const feedback = resource({ ...weather, id: '32', type: 'feedback' })
    const { client } = fakeClient({
      ...QUIET,
      Resources: () => ({
        administrator: true,
        resources: [local, weather, { ...weather, id: '33' }, feedback],
        linkUp: { xixo: 'https://xixo.example.com', systems: ['linux'] },
      }),
      ResourceTypes: () => ({
        resourceTypes: [
          kind({}),
          kind({ type: 'feedback', label: 'Feedback', fields: [] }),
          kind({ type: 's3', label: 'A bucket' }),
        ],
      }),
    })

    show(<Resources />, client, '/settings/resources')

    await userEvent.click(await screen.findByRole('button', { name: 'Add' }))
    const dialog = await screen.findByRole('dialog', { name: 'Add a resource' })
    const card = (name: RegExp) =>
      within(dialog).findByRole('button', {
        name,
      }) as Promise<HTMLButtonElement>

    expect(within(await card(/Weather/)).getByText('2 added')).toBeTruthy()
    expect((await card(/Weather/)).disabled).toBe(false)
    expect(within(await card(/Feedback/)).getByText('Added')).toBeTruthy()
    expect((await card(/Feedback/)).disabled).toBe(true)
    expect(within(await card(/A bucket/)).queryByText('Added')).toBeNull()

    await userEvent.click(await card(/Link up a machine/))
    expect(
      await screen.findByRole('dialog', { name: 'Link up a machine' }),
    ).toBeTruthy()
  })

  test('adding asks one question at a time, hides the rest under Advanced, and can try again', async () => {
    const field = (overrides: Record<string, unknown>) => ({
      name: 'host',
      label: 'Your mail server',
      kind: 'string',
      required: true,
      secret: false,
      asked: true,
      value: null,
      help: null,
      placeholder: null,
      options: null,
      shownWhen: null,
      ...overrides,
    })
    const { client, asked } = fakeClient({
      ...QUIET,
      Resources: () => ({ administrator: true, resources: [local] }),
      ResourceTypes: () => ({
        resourceTypes: [
          kind({
            type: 'imap',
            label: 'A mailbox',
            fields: [
              field({}),
              field({
                name: 'port',
                label: 'Port',
                required: false,
                asked: false,
              }),
              field({
                name: 'password',
                label: 'An app password',
                secret: true,
              }),
            ],
          }),
        ],
      }),
      AttachResource: () => ({
        attachResource: {
          resource: { id: '40', type: 'imap', key: 'imap', name: 'Mailbox' },
          checkError: 'The password was refused.',
          connectUrl: null,
        },
      }),
      UpdateResource: () => ({
        updateResource: {
          resource: { id: '40', type: 'imap', key: 'imap', name: 'Mailbox' },
          checkError: null,
        },
      }),
    })

    show(<Resources />, client, '/settings/resources?attach=1')
    await userEvent.click(
      await screen.findByRole('button', { name: /A mailbox/ }),
    )

    const button = (name: string) =>
      screen.getByRole('button', { name }) as HTMLButtonElement
    expect(button('Continue').disabled).toBe(true)
    expect(screen.queryByLabelText(/An app password/)).toBeNull()

    await userEvent.type(
      screen.getByLabelText(/Your mail server/),
      'imap.example.com{Enter}',
    )
    await userEvent.type(screen.getByLabelText(/An app password/), 'wrong')
    expect(screen.queryByLabelText('Port')).toBeNull()
    await userEvent.click(button('Continue'))

    expect(screen.getByText('Who can use it?')).toBeTruthy()
    expect(screen.getByText('Advanced')).toBeTruthy()
    expect(screen.getByLabelText('Port')).toBeTruthy()
    await userEvent.click(button('Add it'))

    expect(await screen.findByText(/The password was refused/)).toBeTruthy()
    expect(
      asked.find((ask) => ask.name === 'AttachResource')?.variables,
    ).toMatchObject({
      type: 'imap',
      key: null,
      personal: false,
      settings: { host: 'imap.example.com', password: 'wrong' },
    })

    await userEvent.click(button('Back'))
    await userEvent.type(screen.getByLabelText(/An app password/), '2')
    await userEvent.click(button('Continue'))
    await userEvent.click(button('Try again'))

    await waitFor(() =>
      expect(
        asked.find((ask) => ask.name === 'UpdateResource')?.variables,
      ).toMatchObject({ id: '40', settings: { password: 'wrong2' } }),
    )
    expect(asked.filter((ask) => ask.name === 'AttachResource')).toHaveLength(1)
  })

  test('the built-in tools are switches on the hub, listed once, and a member cannot change them', async () => {
    const weather = resource({
      id: '31',
      type: 'weather',
      key: 'weather',
      name: 'Forecasts',
      capabilities: ['weather'],
      defaultStorage: false,
    })
    const tool = (overrides: Record<string, unknown>) => ({
      key: 'weather',
      name: 'Weather',
      does: 'Answers questions about the weather.',
      sends: 'Sends the place.',
      state: 'working',
      checkError: null,
      resourceId: '31',
      ...overrides,
    })
    const answers = (administrator: boolean) => ({
      ...QUIET,
      Setup: () => ({
        setup: {
          maySwitchDefaults: administrator,
          defaults: [
            tool({}),
            tool({
              key: 'curl',
              name: 'Fetch a page',
              state: 'off',
              resourceId: null,
            }),
          ],
        },
      }),
      Resources: () => ({ administrator, resources: [local, weather] }),
      SwitchDefault: () => ({ switchDefault: { default: tool({}) } }),
    })
    const { client, asked } = fakeClient(answers(true))
    const shown = show(<Resources />, client, '/settings/resources')

    const hub = await open('xixo server')
    expect(within(hub).queryByText('Forecasts')).toBeNull()
    const weatherSwitch = await within(hub).findByRole('switch', {
      name: 'Weather',
    })
    expect((weatherSwitch as HTMLInputElement).checked).toBe(true)
    await userEvent.click(
      within(hub).getByRole('switch', { name: 'Fetch a page' }),
    )
    expect(
      asked.find((ask) => ask.name === 'SwitchDefault')?.variables,
    ).toEqual({ key: 'curl', on: true })
    shown.unmount()

    show(
      <Resources />,
      fakeClient(answers(false)).client,
      '/settings/resources',
    )
    const theirs = within(await open('xixo server'))
    expect(
      (
        (await theirs.findByRole('switch', {
          name: 'Weather',
        })) as HTMLInputElement
      ).disabled,
    ).toBe(true)
  })

  test('a machine that went offline stays calm and says when it was last seen', async () => {
    const seenAt = new Date(Date.now() - 3 * 3600 * 1000).toISOString()
    const away = resource({
      ...studio,
      healthy: false,
      checkedAt: new Date().toISOString(),
      checkError: `studio: xixo link was last heard from ${seenAt}`,
      machine: { ...studio.machine, connected: false, seenAt },
    })
    const { client } = fakeClient({
      ...QUIET,
      Resources: () => ({ administrator: true, resources: [local, away] }),
    })

    show(<Resources />, client, '/settings/resources')

    const card = await screen.findByRole('region', { name: 'Studio' })
    expect(card.getAttribute('data-away')).toBe('true')
    expect(card.querySelector('.rrow-error')).toBeNull()
    expect(within(card).getByText('offline · last seen 3h ago')).toBeTruthy()
  })

  test('files waiting to be read are counted on the machine they wait for, and above the cards when any machine that reads for others will do', async () => {
    const away = resource({
      ...studio,
      machine: {
        ...studio.machine,
        connected: false,
        waiting: [{ kind: 'pdf', count: 2 }],
      },
    })
    const short = resource({
      ...local,
      machine: {
        ...local.machine,
        lends: true,
        waiting: [
          { kind: 'media', count: 9 },
          { kind: 'pdf', count: 3 },
        ],
      },
    })
    const { client } = fakeClient({
      ...QUIET,
      Resources: () => ({
        administrator: true,
        waitingForMachines: [{ kind: 'media', count: 12 }],
        resources: [short, away],
      }),
    })

    show(<Resources />, client, '/settings/resources')

    expect(
      await screen.findByText(
        '12 files wait for a machine that reads audio and video',
      ),
    ).toBeTruthy()
    const studioCard = screen.getByRole('region', { name: 'Studio' })
    expect(
      within(studioCard).getByText(/2 files wait for it to come back/),
    ).toBeTruthy()
    const server = screen.getByRole('region', { name: 'xixo server' })
    expect(
      within(server).getByText(
        /12 files wait for it to read PDFs or audio and video/,
      ),
    ).toBeTruthy()
  })

  test('linking up a machine shows one command for the system, and the machine asking appears to approve', async () => {
    const asking = {
      id: '40',
      code: 'WDJB-MJHT',
      status: 'pending',
      hostname: 'studio.local',
      os: 'darwin',
      arch: 'arm64',
      folders: ['/Users/jon/Documents'],
      writable: [],
      remoteIp: '192.0.2.4',
      expiresAt: new Date(Date.now() + 600_000).toISOString(),
      machine: null,
    }
    const { client, asked } = fakeClient({
      ...QUIET,
      Resources: () => ({
        administrator: true,
        resources: [household],
        linkUp: {
          xixo: 'https://xixo.example.com',
          systems: ['darwin', 'linux'],
        },
      }),
      LinkRequests: () => ({ linkRequests: [asking] }),
      ApproveLinkRequest: () => ({
        approveLinkRequest: { request: { ...asking, status: 'approved' } },
      }),
    })

    show(<Resources />, client, '/settings/resources')

    expect(await screen.findByText('studio is asking to link up.')).toBeTruthy()
    await userEvent.click(screen.getByRole('button', { name: 'Review' }))
    const dialog = await screen.findByRole('dialog', {
      name: 'Link up a machine',
    })

    expect(
      within(dialog).getByText(
        'Run this on the machine, then approve it here.',
      ),
    ).toBeTruthy()
    expect(
      within(dialog).getByText(
        'curl -fsSL https://xixo.example.com/link.sh | sh',
      ),
    ).toBeTruthy()
    expect(within(dialog).queryByText(/enroll/)).toBeNull()

    await userEvent.click(within(dialog).getByText('macOS'))
    expect(
      within(dialog).getByText(
        'curl -fsSL https://xixo.example.com/link.sh | sh -s -- ~/Documents ~/Desktop',
      ),
    ).toBeTruthy()

    expect(within(dialog).getByText('WDJB-MJHT')).toBeTruthy()
    expect(within(dialog).getByText(/from 192\.0\.2\.4/)).toBeTruthy()
    await userEvent.click(
      within(dialog).getByRole('button', { name: 'Approve' }),
    )

    expect(
      asked.find((ask) => ask.name === 'ApproveLinkRequest')?.variables,
    ).toEqual({ id: '40', off: [] })
  })

  test('a machine dialog lists the folders it shares as the folders in the catalog, marks the writable ones, and an administrator turns a line of the plan off', async () => {
    const sharing = resource({
      ...studio,
      machine: machineSaid({
        ...studio.machine,
        folders: ['/srv/media', '/srv/inbox'],
        writable: ['/srv/inbox'],
        heldBack: ['lend'],
      }),
    })
    const media = resource({
      id: '22',
      type: 'filesystem',
      key: 'studio-media',
      name: 'media on Studio',
      itemsCount: 216,
      defaultStorage: false,
      syncable: true,
      syncInterval: 3600,
      forOperators: true,
      manageable: true,
      via: 'studio',
      machineId: '7',
      settings: { folder: '/srv/media' },
    })
    const { client, asked } = fakeClient({
      ...QUIET,
      Resources: () => ({
        administrator: true,
        resources: [local, sharing, media],
      }),
      SetMachinePlan: () => ({
        setMachinePlan: {
          resource: {
            id: '7',
            machine: {
              plan: studio.machine.plan,
              tools: [],
            },
          },
        },
      }),
    })

    show(<Resources />, client, '/settings/resources')

    const card = await open('Studio')
    const shared = within(card).getByRole('list', {
      name: 'Folders studio shares',
    })
    const rows = within(shared).getAllByRole('listitem')
    expect(rows).toHaveLength(2)
    expect(within(rows[0]).getByRole('heading').textContent).toBe(
      'media on Studio',
    )
    expect(within(rows[0]).getByText('only its operators')).toBeTruthy()
    expect(rows[0].querySelector('.rrow-says')?.textContent).toBe(
      '/srv/media · 216 items · Read only',
    )
    expect(rows[1].textContent).toBe('/srv/inbox · Read and write')
    expect(
      within(card).getAllByRole('heading', { name: 'media on Studio' }),
    ).toHaveLength(1)
    expect(within(card).queryByText('Files and writing')).toBeNull()
    expect(
      within(card).getByText(/Its own config holds back whole files/),
    ).toBeTruthy()
    expect(
      within(card).getByLabelText(/^Use the Ollama already running on it\./),
    ).toBeTruthy()

    await userEvent.click(
      within(card).getByLabelText(/^Extract text from documents/),
    )

    expect(
      asked
        .filter((ask) => ask.name === 'SetMachinePlan')
        .map((ask) => ask.variables),
    ).toEqual([{ id: '7', key: 'extract', on: false }])
  })

  test('an administrator shows a folder held for its operators to everyone', async () => {
    const media = resource({
      id: '22',
      type: 'filesystem',
      key: 'studio-media',
      name: 'media on Studio',
      defaultStorage: false,
      forOperators: true,
      manageable: true,
      via: 'studio',
      machineId: '7',
      settings: { folder: '/srv/media' },
    })
    const { client, asked } = fakeClient({
      ...QUIET,
      Resources: () => ({
        administrator: true,
        resources: [local, studio, media],
      }),
      SetFolderForEveryone: () => ({
        setFolderForEveryone: {
          resource: { id: '22', forOperators: false, manageable: true },
        },
      }),
    })

    show(<Resources />, client, '/settings/resources')

    await open('Studio')
    await userEvent.click(
      await screen.findByRole('button', { name: 'More for studio-media' }),
    )
    await userEvent.click(
      await screen.findByRole('menuitem', { name: 'Show to everyone' }),
    )

    expect(
      asked.find((ask) => ask.name === 'SetFolderForEveryone')?.variables,
    ).toEqual({ id: '22', everyone: true })
  })

  test('a machine with nothing to add but its folders has no Add to button', async () => {
    const quiet = resource({
      ...studio,
      machine: machineSaid({ ...studio.machine, services: [] }),
    })
    const { client } = fakeClient({
      ...QUIET,
      Resources: () => ({ administrator: true, resources: [local, quiet] }),
    })

    show(<Resources />, client, '/settings/resources')

    const card = await open('Studio')
    expect(within(card).getByText('/srv/photos')).toBeTruthy()
    expect(within(card).queryByRole('button', { name: /Add to/ })).toBeNull()
  })

  test('someone who is not an administrator sees what a machine shares, and no switches', async () => {
    const { client } = fakeClient({
      ...QUIET,
      Resources: () => ({ administrator: false, resources: [local, studio] }),
    })

    show(<Resources />, client, '/settings/resources')

    const card = await open('Studio')
    expect(within(card).getByText('/srv/photos')).toBeTruthy()
    expect(within(card).getByText('Plan')).toBeTruthy()
    expect(within(card).getByText('Catalog media and photos.')).toBeTruthy()
    expect(within(card).queryByRole('switch')).toBeNull()
  })

  test('a machine tile shows its xixo link version, and an administrator pauses its updates', async () => {
    const behind = resource({
      ...studio,
      machine: machineSaid({
        ...studio.machine,
        version: '0.3.0',
        current: false,
        updatesItself: true,
        updateState: 'updating',
      }),
    })
    const { client, asked } = fakeClient({
      ...QUIET,
      Resources: () => ({ administrator: true, resources: [local, behind] }),
      RequestMachineUpdate: () => ({
        requestMachineUpdate: { linkUpdates: { protocol: 1 } },
      }),
    })

    show(<Resources />, client, '/settings/resources')

    const tile = await screen.findByRole('region', { name: 'Studio' })
    expect(
      within(tile).getByText(/xixo link 0\.3\.0, updating to 0\.4\.0/),
    ).toBeTruthy()

    const server = await screen.findByRole('region', { name: 'xixo server' })
    expect(within(server).queryByText(/updating to/)).toBeNull()

    const card = await open('Studio')
    await userEvent.click(
      within(card).getByLabelText(/^Update xixo link automatically/),
    )

    expect(
      asked.find((ask) => ask.name === 'RequestMachineUpdate')?.variables,
    ).toEqual({ id: '7', action: 'pause' })
  })

  test('a machine linked before updates is told to run the link-up command once, even at the same version', async () => {
    const early = resource({
      ...studio,
      machine: machineSaid({
        ...studio.machine,
        version: '0.4.0',
        current: null,
        updatesItself: false,
        updateState: 'manual',
      }),
    })
    const { client } = fakeClient({
      ...QUIET,
      Resources: () => ({ administrator: true, resources: [local, early] }),
    })

    show(<Resources />, client, '/settings/resources')

    const tile = await screen.findByRole('region', { name: 'Studio' })
    expect(
      within(tile).getByText(
        /xixo link 0\.4\.0\. Run the link-up command again so it updates itself/,
      ),
    ).toBeTruthy()
    expect(within(tile).queryByText(/up to date/)).toBeNull()

    const card = await open('Studio')
    expect(
      within(card).queryByLabelText(/^Update xixo link automatically/),
    ).toBeNull()
  })
})
