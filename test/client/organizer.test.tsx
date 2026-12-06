import { screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, test } from 'vitest'
import { Organizer } from '../../app/javascript/components/Organizer'
import { fakeClient, show } from './support/screen'

const space = {
  id: '12',
  key: 'media-xixo',
  name: 'xixo on media',
  charter: { id: '40', key: '/space-media-xixo' },
}

const proposal = (overrides: Record<string, unknown> = {}) => ({
  id: '1',
  status: 'proposed',
  kind: 'move',
  into: 'Screenshots/2026-11',
  twinPath: null,
  reason: 'It is a screenshot from November.',
  fromKey: 'mac-desktop',
  fromPath: 'Screenshot 2026-11-29.png',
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
  test('shows the charter and the queue, and a decision goes to the server', async () => {
    const decided: unknown[] = []
    const { client, asked } = fakeClient({
      FeedSchedule: () => ({
        feed: {
          id: '40',
          key: '/space-media-xixo',
          title: 'Charter for xixo on media',
          timeout: null,
          type: 'xixo:address',
          connectedCount: 0,
          view: null,
          analyses: [],
          schedule: {
            id: '9',
            prompt: 'Screenshots by month.',
            turns: null,
            interval: 3600,
            organizes: false,
            movesPerRun: 20,
            bytesPerRun: '2147483648',
            layout: 'month',
            sources: [],
            scheduled: true,
            pausedAt: null,
            nextRunAt: null,
            ranAt: null,
          },
        },
      }),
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
            decidedAt: new Date().toISOString(),
            decidedBy: 'jon',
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
            reason: 'The space holds these bytes already.',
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
      SaveFeed: (variables) => ({
        saveFeed: {
          feed: {
            id: '40',
            key: '/space-media-xixo',
            title: 'Charter',
            view: null,
            spaceId: variables.spaceId,
          },
        },
      }),
    })

    show(
      <Organizer
        space={space}
        administrator
        onClose={() => {}}
        onChanged={() => {}}
      />,
      client,
    )

    expect(
      await screen.findByDisplayValue('Screenshots by month.'),
    ).toBeTruthy()
    const queue = await screen.findByRole('region', { name: 'Proposed moves' })
    expect(queue.textContent).toContain('3 moves wait for you')
    expect(queue.textContent).toContain(
      'mac-desktop:Screenshot 2026-11-29.png → media-xixo/Screenshots/2026-11',
    )
    expect(queue.textContent).toContain(
      'remove mac-desktop:march copy.pdf, already at media-xixo/Finance/2026/march.pdf',
    )
    expect(screen.getByDisplayValue('By year and month')).toBeTruthy()
    expect(queue.textContent).toContain('March invoice')
    expect(queue.textContent).toContain('moved')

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

    await userEvent.click(screen.getByRole('button', { name: 'Save charter' }))
    const saved = asked.find((held) => held.name === 'SaveFeed')
    expect(saved?.variables).toEqual({
      id: '40',
      spaceId: '12',
      prompt: 'Screenshots by month.',
      interval: 3600,
      organizes: false,
      movesPerRun: 20,
      bytesPerRun: '2147483648',
      layout: 'month',
    })
  })

  test('without a charter yet, it offers to write one and asks for nothing else', async () => {
    const { client, asked } = fakeClient({
      Proposals: () => ({ proposals: [] }),
    })

    show(
      <Organizer
        space={{ ...space, charter: null }}
        administrator
        onClose={() => {}}
        onChanged={() => {}}
      />,
      client,
    )

    expect(await screen.findByText('Nothing is waiting for you')).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Write charter' })).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'Run now' })).toBeNull()
    expect(asked.map((held) => held.name)).toEqual(['Proposals'])
  })
})
