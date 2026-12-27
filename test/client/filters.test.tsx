import type { Account } from '@masks/client'
import { fireEvent, screen, waitFor, within } from '@testing-library/react'
import { Route, Routes } from 'react-router-dom'
import { describe, expect, test } from 'vitest'
import { AddProvider } from '../../app/javascript/components/Add'
import { Catalog } from '../../app/javascript/components/Catalog'
import { Front } from '../../app/javascript/components/Front'
import { FrontDoorProvider } from '../../app/javascript/components/FrontDoor'
import { UploadsProvider } from '../../app/javascript/components/Uploads'
import { fakeClient, openFilters, page, show } from './support/screen'

const counts = {
  where: [
    { key: '2', count: 7 },
    { key: '3', count: 4 },
  ],
  analysis: [
    { key: 'analyzed', count: 3 },
    { key: 'waiting', count: 6 },
    { key: 'parked', count: 2 },
    { key: 'failed', count: 0 },
  ],
  kind: [
    { key: 'image', count: 5 },
    { key: 'video', count: 2 },
    { key: 'pdf', count: 0 },
  ],
  when: [
    { key: 'day', count: 1 },
    { key: 'week', count: 2 },
    { key: 'month', count: 3 },
    { key: 'year', count: 11 },
  ],
}

const row = {
  id: '9',
  type: 'xixo:file',
  key: 'clip.mp4',
  title: 'clip.mp4',
  mime: 'video/mp4',
  summary: null,
  thumbnailUrl: null,
  staged: false,
  analyzedAt: null,
  unsummarized: 'Waiting for box, where it lives, to come back.',
  createdAt: new Date().toISOString(),
  parent: null,
}

const view = {
  id: '7',
  key: '/images',
  title: null,
  type: 'xixo:address',
  connectedCount: 1,
  schedule: null,
  view: {
    type: null,
    query: null,
    slice: {
      machineId: null,
      resourceId: null,
      analysis: null,
      kind: 'image',
      within: null,
    },
  },
}

function showFiltered(at = '/', feeds: unknown[] = []) {
  const fake = fakeClient({
    Resources: () => ({
      resources: [
        {
          id: '3',
          type: 's3',
          key: 'bucket',
          name: null,
          capabilities: ['storage'],
          defaultStorage: true,
          movable: false,
          settings: {},
        },
      ],
    }),
    FeedSchedule: () => ({
      feed: { ...view, timeout: null, analyses: [] },
    }),
    SaveView: () => ({ saveFeed: { feed: view } }),
    ExportFeeds: () => ({
      exportFeeds: { run: { id: '1', status: 'queued' } },
    }),
    Settings: () => ({
      settings: [
        { key: 'setup_checklist', level: 'personal', value: 'hidden' },
      ],
    }),
    Feeds: () => ({ feeds: page(feeds) }),
    Catalog: () => ({ feeds: page([row]) }),
    Search: () => ({ search: page([row]) }),
    Types: () => ({ types: [{ type: 'xixo:note', count: 2 }] }),
    FrontCounts: () => ({
      podcasts: [],
      todoLists: [],
      albums: [],
      movies: [],
      tv: [],
      sliceCounts: { kind: [] },
    }),
    SliceCounts: () => ({ sliceCounts: counts }),
    AnalysisCounts: () => ({ sliceCounts: { analysis: counts.analysis } }),
    KindCounts: () => ({ sliceCounts: { kind: counts.kind } }),
    Places: () => ({
      resources: [
        { id: '1', type: 'machine', key: 'box', name: 'box', machineId: null },
        {
          id: '2',
          type: 'filesystem',
          key: 'media',
          name: 'Media',
          machineId: '1',
        },
        { id: '3', type: 's3', key: 'bucket', name: null, machineId: null },
      ],
    }),
  })

  show(
    <UploadsProvider>
      <AddProvider>
        <FrontDoorProvider>
          <Front account={{ subject: '1' } as Account} who="Ana" />
          <Routes>
            <Route path="/" element={<Catalog />} />
            <Route path="/:slug" element={<Catalog />} />
          </Routes>
        </FrontDoorProvider>
      </AddProvider>
    </UploadsProvider>,
    fake.client,
    at,
  )

  return fake
}

describe('Filters', () => {
  test('the list opens unfiltered, newest first, with filters behind the logo', async () => {
    const { asked } = showFiltered()

    expect(await screen.findByRole('button', { name: 'Go to' })).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'Save this view' })).toBeNull()

    await waitFor(() =>
      expect(asked.map((ask) => ask.name)).toContain('Catalog'),
    )
    const listed = asked.find((ask) => ask.name === 'Catalog')
    expect(listed?.variables.analysis).toBeNull()
    expect(listed?.variables.machineId).toBeNull()
    expect(listed?.variables.order).toBeNull()
  })

  test('the filters show how many each choice holds, and picking one filters the list', async () => {
    const { asked } = showFiltered()

    await openFilters()
    const where = await screen.findByRole('combobox', { name: 'Where' })
    const media = await within(where).findByRole('option', {
      name: 'Media (7)',
    })
    expect(within(where).getByRole('option', { name: /^bucket/ })).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'PDFs' })).toBeNull()

    fireEvent.change(where, {
      target: { value: (media as HTMLOptionElement).value },
    })

    expect(
      await screen.findByRole('button', { name: 'Clear Media' }),
    ).toBeTruthy()
    await waitFor(() =>
      expect(
        asked.some(
          (ask) => ask.name === 'Catalog' && ask.variables.resourceId === '2',
        ),
      ).toBe(true),
    )
  })

  test('counting starts with the menu, and no choice says 0 before its count is in', async () => {
    const { asked } = showFiltered()
    const counted = () =>
      asked.filter((ask) => /^(Slice|Analysis)Counts$/.test(ask.name)).length

    const menu = await screen.findByRole('button', { name: 'Go to' })
    expect(counted()).toBe(0)
    fireEvent.click(menu)
    await waitFor(() => expect(counted()).toBe(2))

    const analysis = await screen.findByRole('combobox', { name: 'Analysis' })
    expect(
      await within(analysis).findByRole('option', { name: 'Failed (0)' }),
    ).toBeTruthy()
    expect(counted()).toBe(2)
  })

  test('a kind and a type replace each other', async () => {
    const { asked } = showFiltered('/?kind=image')

    await openFilters()
    fireEvent.click(await screen.findByRole('button', { name: /Notes$/ }))

    await waitFor(() => {
      const listed = asked.filter((ask) => ask.name === 'Catalog').pop()
      expect(listed?.variables.types).toEqual(['xixo:note'])
      expect(listed?.variables.kind).toBeNull()
    })
  })

  test('the oldest items can come first', async () => {
    const { asked } = showFiltered()

    await openFilters()
    fireEvent.change(await screen.findByRole('combobox', { name: 'Sort' }), {
      target: { value: 'oldest' },
    })

    await waitFor(() =>
      expect(
        asked.filter((ask) => ask.name === 'Catalog').pop()?.variables.order,
      ).toBe('oldest'),
    )
  })

  test('each filter in the address shows below the bar and can be cleared there, and a waiting row says what it waits for', async () => {
    const { asked } = showFiltered('/?analysis=parked&kind=image&added=week')

    expect(
      await screen.findByRole('button', {
        name: 'Clear Waiting for a machine or a model server',
      }),
    ).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Clear Past week' })).toBeTruthy()
    expect(
      screen.getByRole('button', { name: 'Go to, 3 filters on' }),
    ).toBeTruthy()
    expect(
      await screen.findByText('Waiting for box, where it lives, to come back.'),
    ).toBeTruthy()

    const listed = asked.find((ask) => ask.name === 'Catalog')
    expect(listed?.variables.analysis).toBe('parked')
    expect(listed?.variables.kind).toBe('image')
    expect(listed?.variables.within).toBe('week')

    fireEvent.click(screen.getByRole('button', { name: 'Clear Photos' }))
    expect(
      await screen.findByRole('button', { name: 'Go to, 2 filters on' }),
    ).toBeTruthy()

    fireEvent.click(screen.getByRole('button', { name: 'Clear all' }))
    expect(await screen.findByRole('button', { name: 'Go to' })).toBeTruthy()
  })

  test('the panel stays open while one filter after another is set', async () => {
    const { asked } = showFiltered()

    await openFilters()
    fireEvent.click(await screen.findByRole('button', { name: '2 Videos' }))
    expect(
      await screen.findByRole('button', { name: 'Go to, 1 filter on' }),
    ).toBeTruthy()
    fireEvent.change(screen.getByRole('combobox', { name: 'Added' }), {
      target: { value: 'week' },
    })

    await waitFor(() => {
      const listed = asked.filter((ask) => ask.name === 'Catalog').pop()
      expect(listed?.variables.kind).toBe('video')
      expect(listed?.variables.within).toBe('week')
    })
    expect(
      screen
        .getByRole('button', { name: '2 Videos' })
        .getAttribute('aria-pressed'),
    ).toBe('true')

    fireEvent.click(screen.getByRole('button', { name: 'Reset' }))
    expect(await screen.findByRole('button', { name: 'Go to' })).toBeTruthy()
  })

  test('a search can be narrowed to a type, and shows no sort', async () => {
    const { asked } = showFiltered('/?q=tea&sort=oldest&added=week')

    await openFilters()
    expect(
      screen.queryByRole('button', { name: 'Clear Oldest first' }),
    ).toBeNull()
    fireEvent.click(await screen.findByRole('button', { name: /Notes$/ }))

    await waitFor(() => {
      expect(
        asked.filter((ask) => ask.name === 'Search').pop()?.variables.types,
      ).toEqual(['xixo:note'])
      const counted = asked.filter((ask) => ask.name === 'KindCounts').pop()
      expect(counted?.variables.query).toBe('tea')
      expect(counted?.variables.within).toBe('week')
      expect(counted?.variables.types).toEqual(['xixo:file', 'xixo:note'])
    })
  })

  test('a feed keeps the sort that is on', async () => {
    showFiltered('/?kind=image&sort=oldest', [view])

    await openFilters()
    const feed = await screen.findByRole('link', { name: '/images' })
    expect(feed.getAttribute('href')).toBe('/images?kind=image&sort=oldest')
  })

  test('a filtered list keeps its tools, and an export carries the filters', async () => {
    const { asked } = showFiltered('/?kind=image&machine=1')

    await openFilters()
    fireEvent.click(await screen.findByText('Export these…'))

    expect(
      await screen.findByText(
        'Only photos, on box, as the catalog is filtered now.',
      ),
    ).toBeTruthy()

    fireEvent.click(screen.getByRole('button', { name: 'Export' }))

    await waitFor(() =>
      expect(asked.map((ask) => ask.name)).toContain('ExportFeeds'),
    )
    const exported = asked.find((ask) => ask.name === 'ExportFeeds')
    expect(exported?.variables.kind).toBe('image')
    expect(exported?.variables.machineId).toBe('1')
    expect(exported?.variables.within).toBeNull()
  })

  test('the filters can be saved as a view, which lists what they pick out', async () => {
    const { asked } = showFiltered('/?kind=image', [view])

    fireEvent.click(
      await screen.findByRole('button', { name: 'Save this view' }),
    )

    expect(await screen.findByText(/A view of photos\./)).toBeTruthy()
    expect((screen.getByLabelText('Address') as HTMLInputElement).value).toBe(
      'photos',
    )

    fireEvent.click(screen.getByRole('button', { name: 'Save view' }))

    await waitFor(() =>
      expect(asked.map((ask) => ask.name)).toContain('SaveView'),
    )
    const saved = asked.find((ask) => ask.name === 'SaveView')
    expect(saved?.variables.key).toBe('photos')
    expect(saved?.variables.kind).toBe('image')
    expect(saved?.variables.viewType).toBeNull()

    expect(await screen.findByText('A view of photos.')).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'Run now' })).toBeNull()
    await waitFor(() => {
      const listed = asked.filter((ask) => ask.name === 'Catalog').pop()
      expect(listed?.variables.connectedTo).toBe('7')
    })
  })
})
