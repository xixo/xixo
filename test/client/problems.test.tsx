import { screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { Route, Routes } from 'react-router-dom'
import { describe, expect, test } from 'vitest'
import { Problems } from '../../app/javascript/components/Problems'
import { Settings } from '../../app/javascript/components/Settings'
import { fakeClient, show } from './support/screen'

const now = () => new Date().toISOString()

const caught = (overrides: Record<string, unknown> = {}) => ({
  id: '1',
  kind: 'error',
  title: 'RuntimeError in Thing#go',
  cause: null,
  advice: null,
  explainedBy: null,
  errorClass: 'RuntimeError',
  message: 'it broke',
  place: "app/models/thing.rb:3:in 'Thing#go'",
  version: '1.2.3',
  times: 18000,
  firstAt: now(),
  lastAt: now(),
  closedAt: null,
  ...overrides,
})

const page = (
  <Routes>
    <Route path="/settings" element={<Settings />}>
      <Route path="problems" element={<Problems />} />
    </Route>
  </Routes>
)

describe('the Problems page', () => {
  test('lists the open problems, and the closed ones when asked', async () => {
    const { client, asked } = fakeClient({
      OpenProblems: () => ({ administrator: true, problems: [{ id: '1' }] }),
      Problems: ({ closed }) => ({
        administrator: true,
        problems: closed
          ? [
              caught({
                id: '2',
                kind: 'check',
                title: 'Analysis has stopped moving',
                cause: 'No file finished.',
                closedAt: now(),
              }),
            ]
          : [caught()],
      }),
    })

    show(page, client, '/settings/problems')

    const row = (await screen.findByText('RuntimeError in Thing#go')).closest(
      'li',
    ) as HTMLElement
    expect(within(row).getByText(/18,000 times/)).toBeTruthy()
    expect(within(row).getByText('it broke')).toBeTruthy()
    expect(screen.getByRole('link', { name: /Problems\s*1/ })).toBeTruthy()

    await userEvent.click(screen.getByRole('button', { name: 'Closed' }))
    expect(await screen.findByText('Analysis has stopped moving')).toBeTruthy()
    expect(screen.getByText(/^Closed just now/)).toBeTruthy()
    expect(asked.at(-1)?.variables).toEqual({ closed: true })
  })

  test('is not offered to a member', async () => {
    const { client } = fakeClient({
      OpenProblems: () => ({ administrator: false, problems: null }),
      Problems: () => ({ administrator: false, problems: null }),
    })

    show(page, client, '/settings/problems')

    expect(
      await screen.findByText('Only an administrator can see problems.'),
    ).toBeTruthy()
    expect(screen.queryByRole('link', { name: /Problems/ })).toBeNull()
  })
})
