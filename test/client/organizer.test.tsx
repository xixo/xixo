import { screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, test } from 'vitest'
import { Organizers } from '../../app/javascript/components/Organizer'
import { fakeClient, show } from './support/screen'

const folders = [
  { id: '12', key: 'media-xixo', name: 'xixo on media', place: 'media' },
  { id: '13', key: 'mac-desktop', name: 'Desktop', place: 'geiger-m2' },
]

const models = [
  { id: '30', key: 'ollama-media', name: 'Ollama on media', place: 'media' },
]

const organizer = {
  id: '40',
  key: '/organize-media-xixo',
  prompt: 'Screenshots by month.',
  interval: 3600,
  nextRunAt: new Date(Date.now() + 20 * 60_000).toISOString(),
  ranAt: null,
  paused: false,
  running: false,
  failure: null,
  layout: 'month',
  movesPerRun: 20,
  bytesPerRun: '2147483648',
  sources: ['mac-desktop'],
  waiting: 3,
  folder: { id: '12', key: 'media-xixo', name: 'xixo on media' },
  runsOn: { id: '30', key: 'ollama-media', name: 'Ollama on media' },
}

const proposal = (overrides: Record<string, unknown> = {}) => ({
  id: '1',
  status: 'proposed',
  kind: 'move',
  into: 'Screenshots/2026-11',
  twinPath: null,
  reason: 'It is a screenshot from November.',
  sure: false,
  fromKey: 'mac-desktop',
  fromPath: 'Screenshot 2026-11-29.png',
  size: null,
  createdAt: new Date().toISOString(),
  decidedAt: null,
  decidedBy: null,
  undoable: false,
  undoUntil: null,
  undoError: null,
  feed: { id: '7', key: 'Screenshot 2026-11-29.png', title: null },
  run: null,
  ...overrides,
})

describe('the organizer', () => {
  test('lists each organizer, opens it, and sends decisions and edits to the server', async () => {
    const decided: unknown[] = []
    const { client, asked } = fakeClient({
      Organizers: () => ({ organizers: [organizer] }),
      Proposals: () => ({
        proposals: [
          proposal(),
          proposal({
            id: '2',
            feed: { id: '8', key: 'invoice.pdf', title: 'March invoice' },
            into: 'Finance/2026',
            reason: 'An invoice.',
          }),
          proposal({
            id: '3',
            status: 'done',
            sure: true,
            decidedAt: new Date().toISOString(),
            decidedBy: 'charter',
            undoable: true,
            undoUntil: new Date(Date.now() + 29 * 86_400_000).toISOString(),
          }),
          proposal({
            id: '4',
            kind: 'remove',
            into: '',
            twinPath: 'Finance/2026/march.pdf',
            feed: { id: '9', key: 'march copy.pdf', title: null },
            fromPath: 'march copy.pdf',
            reason: 'The folder holds these bytes already.',
          }),
        ],
      }),
      DecideProposal: (variables) => {
        decided.push(variables)
        return {
          decideProposal: {
            proposal: {
              id: variables.id,
              status: 'moving',
              run: { id: '5', status: 'queued' },
            },
          },
        }
      },
      UndoProposal: (variables) => {
        decided.push({ undo: variables.id })
        return {
          undoProposal: { proposal: { id: variables.id, status: 'returning' } },
        }
      },
      SaveOrganizer: (variables) => ({
        saveOrganizer: {
          organizer: { ...organizer, prompt: variables.prompt },
        },
      }),
    })

    show(
      <Organizers
        folders={folders}
        models={models}
        administrator
        opening={null}
        onOpened={() => {}}
      />,
      client,
    )

    const tile = await screen.findByRole('button', { name: /xixo on media/ })
    expect(tile.textContent).toContain('3 waiting')
    expect(tile.textContent).toContain('Screenshots by month.')
    expect(tile.textContent).toContain('on media · Every hour · next run in')
    expect(tile.textContent).toContain('runs on Ollama on media')

    await userEvent.click(tile)
    expect(
      await screen.findByDisplayValue('Screenshots by month.'),
    ).toBeTruthy()
    expect(screen.getByDisplayValue('Ollama on media on media')).toBeTruthy()
    expect(screen.getByDisplayValue('By year and month')).toBeTruthy()

    const queue = await screen.findByRole('region', { name: 'Proposed moves' })
    expect(queue.textContent).toContain('3 moves wait for you')
    expect(queue.textContent).toContain(
      'mac-desktop:Screenshot 2026-11-29.png → media-xixo/Screenshots/2026-11',
    )
    expect(queue.textContent).toContain(
      'remove mac-desktop:march copy.pdf, already at media-xixo/Finance/2026/march.pdf',
    )
    expect(queue.textContent).toContain('March invoice')
    expect(queue.textContent).toContain('moved on its own')

    await userEvent.click(
      within(queue).getAllByRole('button', { name: 'Approve' })[0],
    )
    expect(decided).toEqual([{ id: '1', approve: true }])

    await userEvent.click(
      within(queue).getAllByRole('button', { name: 'Decline' })[0],
    )
    expect(decided[1]).toEqual({ id: '1', approve: false })

    await userEvent.click(screen.getByRole('button', { name: 'Approve all 3' }))
    expect(decided.length).toBe(5)

    await userEvent.click(within(queue).getByRole('button', { name: 'Undo' }))
    expect(decided[5]).toEqual({ undo: '3' })

    const prompt = screen.getByLabelText('Prompt')
    await userEvent.clear(prompt)
    await userEvent.type(prompt, 'Screenshots by year.')
    await userEvent.click(screen.getByRole('button', { name: 'Save' }))
    const saved = asked.find((held) => held.name === 'SaveOrganizer')
    expect(saved?.variables).toEqual({
      id: '40',
      folderId: null,
      prompt: 'Screenshots by year.',
      interval: 3600,
      runsOnId: '30',
      layout: 'month',
      movesPerRun: 20,
      bytesPerRun: '2147483648',
      fromId: null,
    })
  })

  test('Organize… on a folder opens a new organizer for it that runs every hour on the default model server', async () => {
    const { client, asked } = fakeClient({
      Organizers: () => ({ organizers: [] }),
      SaveOrganizer: (variables) => ({
        saveOrganizer: {
          organizer: {
            ...organizer,
            id: '41',
            prompt: variables.prompt,
            runsOn: null,
            folder: { id: '13', key: 'mac-desktop', name: 'Desktop' },
          },
        },
      }),
      Proposals: () => ({ proposals: [] }),
    })

    show(
      <Organizers
        folders={folders}
        models={models}
        administrator
        opening={folders[1]}
        onOpened={() => {}}
      />,
      client,
    )

    expect(
      await screen.findByText(/An organizer keeps a folder in order/),
    ).toBeTruthy()
    expect(await screen.findByText('Organize Desktop')).toBeTruthy()
    expect(screen.getByDisplayValue('Desktop on geiger-m2')).toBeTruthy()
    expect(screen.getByDisplayValue('Every hour')).toBeTruthy()
    expect(screen.getByDisplayValue('The default model server')).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'Run now' })).toBeNull()

    const create = screen.getByRole('button', { name: 'Create organizer' })
    expect(create.hasAttribute('disabled')).toBe(true)
    await userEvent.type(screen.getByLabelText('Prompt'), 'Tidy the Desktop.')
    await userEvent.click(create)

    const saved = asked.find((held) => held.name === 'SaveOrganizer')
    expect(saved?.variables).toEqual({
      id: null,
      folderId: '13',
      prompt: 'Tidy the Desktop.',
      interval: 3600,
      runsOnId: null,
      layout: '',
      movesPerRun: 20,
      bytesPerRun: '2147483648',
      fromId: null,
    })
    expect(await screen.findByRole('button', { name: 'Run now' })).toBeTruthy()
  })

  test('Organize… on a read-only folder copies from it into a writable folder', async () => {
    const documents = {
      id: '14',
      key: 'mac-documents',
      name: 'Documents',
      place: 'geiger-m2',
    }
    const { client, asked } = fakeClient({
      Organizers: () => ({ organizers: [] }),
      SaveOrganizer: (variables) => ({
        saveOrganizer: {
          organizer: {
            ...organizer,
            prompt: variables.prompt,
            sources: ['mac-documents'],
          },
        },
      }),
      Proposals: () => ({
        proposals: [proposal({ kind: 'copy', fromKey: 'mac-documents' })],
      }),
    })

    show(
      <Organizers
        folders={folders}
        models={models}
        administrator
        opening={documents}
        onOpened={() => {}}
      />,
      client,
    )

    expect(await screen.findByText('Organize Documents')).toBeTruthy()
    expect(
      screen.getByText(
        'Documents on geiger-m2 is read only. The organizer copies its files into this folder, and the originals stay where they are.',
      ),
    ).toBeTruthy()
    expect(
      screen.getByDisplayValue('Copy in what lands in Documents on geiger-m2.'),
    ).toBeTruthy()
    const create = screen.getByRole('button', { name: 'Create organizer' })
    expect(create.hasAttribute('disabled')).toBe(true)

    await userEvent.click(screen.getByRole('combobox', { name: 'Copy into' }))
    await userEvent.click(
      await screen.findByRole('option', { name: 'xixo on media on media' }),
    )
    await userEvent.click(create)

    const saved = asked.find((held) => held.name === 'SaveOrganizer')
    expect(saved?.variables).toMatchObject({
      folderId: '12',
      fromId: '14',
      prompt: 'Copy in what lands in Documents on geiger-m2.',
    })
    const queue = await screen.findByRole('region', { name: 'Proposed moves' })
    expect(queue.textContent).toContain(
      'copy mac-documents:Screenshot 2026-11-29.png → media-xixo/Screenshots/2026-11',
    )
  })
})
