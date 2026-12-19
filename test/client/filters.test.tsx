import { fireEvent, screen, waitFor } from '@testing-library/react'
import { Route, Routes } from 'react-router-dom'
import { describe, expect, test } from 'vitest'
import { AddProvider } from '../../app/javascript/components/Add'
import { Catalog } from '../../app/javascript/components/Catalog'
import { UploadsProvider } from '../../app/javascript/components/Uploads'
import { fakeClient, page, show } from './support/screen'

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
    Types: () => ({ types: [] }),
    FrontCounts: () => ({
      todoLists: [],
      albums: [],
      sliceCounts: { kind: [] },
    }),
    SliceCounts: () => ({ sliceCounts: counts }),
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
        <Routes>
          <Route path="/" element={<Catalog />} />
          <Route path="/:slug" element={<Catalog />} />
        </Routes>
      </AddProvider>
    </UploadsProvider>,
    fake.client,
    at,
  )

  return fake
}

describe('Filters', () => {
  test('the list opens unfiltered, with a chip for each filter', async () => {
    const { asked } = showFiltered()

    expect(await screen.findByRole('button', { name: 'Where' })).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Analysis' })).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Kind' })).toBeTruthy()
    expect(screen.getByRole('button', { name: 'When' })).toBeTruthy()

    await waitFor(() =>
      expect(asked.map((ask) => ask.name)).toContain('Catalog'),
    )
    const listed = asked.find((ask) => ask.name === 'Catalog')
    expect(listed?.variables.analysis).toBeNull()
    expect(listed?.variables.machineId).toBeNull()
  })

  test('a menu shows how many each choice holds, and picking one filters the list', async () => {
    const { asked } = showFiltered()

    fireEvent.click(await screen.findByRole('button', { name: 'Where' }))
    expect(await screen.findByText('Media')).toBeTruthy()
    expect(screen.getByText('bucket')).toBeTruthy()
    expect(screen.getAllByText('7').length).toBeGreaterThan(0)

    fireEvent.click(screen.getByText('Media'))

    expect(
      await screen.findByRole('button', { name: 'Where: Media' }),
    ).toBeTruthy()
    await waitFor(() =>
      expect(
        asked.some(
          (ask) => ask.name === 'Catalog' && ask.variables.resourceId === '2',
        ),
      ).toBe(true),
    )
  })

  test('filters set in the address are filled chips with a clear mark, and a waiting row says what it waits for', async () => {
    const { asked } = showFiltered('/?analysis=parked&kind=image&added=week')

    expect(
      await screen.findByRole('button', {
        name: 'Analysis: Waiting for a machine or a model server',
      }),
    ).toBeTruthy()
    expect(screen.getByRole('button', { name: 'Kind: images' })).toBeTruthy()
    expect(screen.getByRole('button', { name: 'When: Past week' })).toBeTruthy()
    expect(
      await screen.findByText('Waiting for box, where it lives, to come back.'),
    ).toBeTruthy()

    const listed = asked.find((ask) => ask.name === 'Catalog')
    expect(listed?.variables.analysis).toBe('parked')
    expect(listed?.variables.kind).toBe('image')
    expect(listed?.variables.within).toBe('week')

    fireEvent.click(screen.getByRole('button', { name: 'Clear kind' }))

    expect(await screen.findByRole('button', { name: 'Kind' })).toBeTruthy()
  })

  test('a filtered list keeps its tools, and an export carries the filters', async () => {
    const { asked } = showFiltered('/?kind=image&machine=1')

    fireEvent.click(await screen.findByRole('button', { name: 'More' }))
    fireEvent.click(await screen.findByText('Export these…'))

    expect(
      await screen.findByText(
        'Only images, on box, as the catalog is filtered now.',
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

    expect(await screen.findByText(/A view of images\./)).toBeTruthy()
    expect((screen.getByLabelText('Address') as HTMLInputElement).value).toBe(
      'images',
    )

    fireEvent.click(screen.getByRole('button', { name: 'Save view' }))

    await waitFor(() =>
      expect(asked.map((ask) => ask.name)).toContain('SaveView'),
    )
    const saved = asked.find((ask) => ask.name === 'SaveView')
    expect(saved?.variables.key).toBe('images')
    expect(saved?.variables.kind).toBe('image')
    expect(saved?.variables.viewType).toBeNull()

    expect(await screen.findByText('A view of images.')).toBeTruthy()
    expect(screen.queryByRole('button', { name: 'Run now' })).toBeNull()
    await waitFor(() => {
      const listed = asked.filter((ask) => ask.name === 'Catalog').pop()
      expect(listed?.variables.connectedTo).toBe('7')
    })
  })
})
