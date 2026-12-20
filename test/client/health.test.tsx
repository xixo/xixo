import { screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { Route, Routes } from 'react-router-dom'
import { describe, expect, test } from 'vitest'
import { Health } from '../../app/javascript/components/Health'
import { Settings } from '../../app/javascript/components/Settings'
import { fakeClient, show } from './support/screen'

const now = () => new Date().toISOString()
const hoursAgo = (hours: number) =>
  new Date(
    (Math.floor(Date.now() / 3_600_000) - hours) * 3_600_000,
  ).toISOString()

const caught = (overrides: Record<string, unknown> = {}) => ({
  id: '1',
  kind: 'error',
  source: 'web',
  title: 'TypeError in Page',
  cause: null,
  advice: null,
  explainedBy: null,
  errorClass: 'TypeError',
  message: 'it broke',
  place: "app/javascript/components/Page.tsx:3:in 'Page'",
  stack: ["app/javascript/components/Page.tsx:3:in 'Page'", 'other.js:9'],
  screen: '/podcasts/:id',
  platform: 'Chrome 140, macOS',
  version: '1.2.3',
  times: 18000,
  firstAt: now(),
  lastAt: now(),
  closedAt: null,
  ...overrides,
})

const checks = [
  { name: 'database', passing: true, detail: null },
  { name: 'machines', passing: true, detail: null },
]

const measures = [
  {
    name: 'finished',
    label: null,
    points: [
      { at: hoursAgo(2), value: 1200 },
      { at: hoursAgo(1), value: 34 },
    ],
  },
  {
    name: 'model_calls',
    label: 'small',
    points: [{ at: hoursAgo(1), value: 4 }],
  },
  {
    name: 'model_seconds',
    label: 'small',
    points: [{ at: hoursAgo(1), value: 2.5 }],
  },
]

const page = (
  <Routes>
    <Route path="/settings" element={<Settings />}>
      <Route path="health" element={<Health />} />
    </Route>
  </Routes>
)

const answers = (problems: unknown[], held: unknown = { checks, measures }) =>
  fakeClient({
    OpenProblems: () => ({ administrator: true, problems }),
    Health: () => ({ administrator: true, health: held, problems }),
    Problems: () => ({
      administrator: true,
      problems: [
        caught({
          id: '2',
          kind: 'check',
          source: 'server',
          title: 'Analysis has stopped moving',
          closedAt: now(),
        }),
      ],
    }),
  })

describe('the Health page', () => {
  test('says everything is working, and tells the charts as numbers', async () => {
    const { client, asked } = answers([])
    show(page, client, '/settings/health')

    expect(await screen.findByText('Everything is working')).toBeTruthy()
    expect(screen.queryByText('Open problems')).toBeNull()

    const files = screen.getByText('Files analyzed').closest('figure')
    expect(within(files as HTMLElement).getAllByText('1,234')).toBeTruthy()
    expect(within(files as HTMLElement).getAllByRole('row').length).toBe(2)
    expect(screen.getAllByText('2.5 s').length).toBeGreaterThan(0)

    await userEvent.click(screen.getByRole('button', { name: '30 days' }))
    expect(asked.at(-1)?.variables).toEqual({ days: 30 })
  })

  test('lists the open problems, and the closed ones when asked', async () => {
    const { client } = answers([caught()])
    show(page, client, '/settings/health')

    const row = (await screen.findByText('TypeError in Page')).closest(
      'li',
    ) as HTMLElement
    expect(within(row).getByText(/Web app · 18,000 times/)).toBeTruthy()
    expect(within(row).getByText('/podcasts/:id')).toBeTruthy()
    expect(within(row).getByText(/other\.js:9/)).toBeTruthy()
    expect(screen.getByText('1 open problem')).toBeTruthy()
    expect(
      screen.getByRole('link', { name: 'Account' }).getAttribute('href'),
    ).toBe('/settings/account')

    await userEvent.click(
      screen.getByRole('button', { name: 'Show closed problems' }),
    )
    expect(await screen.findByText('Analysis has stopped moving')).toBeTruthy()
  })

  test('names what is away', async () => {
    const { client } = answers([], {
      measures: [],
      checks: [
        {
          name: 'machines',
          passing: false,
          detail: 'shed is not connected.',
        },
      ],
    })
    show(page, client, '/settings/health')

    expect(await screen.findByText('shed is not connected.')).toBeTruthy()
    expect(screen.queryByText('Everything is working')).toBeNull()
    expect(screen.getByText(/The first counts show/)).toBeTruthy()
  })

  test('is not offered to a member', async () => {
    const { client } = fakeClient({
      OpenProblems: () => ({ administrator: false, problems: null }),
      Health: () => ({ administrator: false, health: null, problems: null }),
    })
    show(page, client, '/settings/health')

    expect(
      await screen.findByText('Only an administrator can see this page.'),
    ).toBeTruthy()
    expect(screen.queryByRole('link', { name: /Health/ })).toBeNull()
  })
})
