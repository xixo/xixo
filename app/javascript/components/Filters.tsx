import {
  IconArrowsSort,
  IconCalendar,
  IconFolder,
  IconLayoutGrid,
  IconSparkles,
  IconX,
} from '@tabler/icons-react'
import { type ReactNode, useMemo } from 'react'
import { createPortal } from 'react-dom'
import { useSearchParams } from 'react-router-dom'
import {
  AnalysisCountsDocument,
  KindCountsDocument,
  PlacesDocument,
  SliceCountsDocument,
  TypesDocument,
} from 'xixo'
import { useQuery } from 'xixo/react'
import { glyphOf, headingOf, KEPT, SHORTS, TYPE, typeFrom } from '../looks'
import { useFilterPage, useFrontDoor } from './FrontDoor'
import { Line, PickLine, Section } from './Grouped'

const SLICE_PARAMS = [
  'machine',
  'resource',
  'analysis',
  'kind',
  'added',
] as const

export const LISTING_PARAMS = [...SLICE_PARAMS, 'sort'] as const

export function orderOf(params: URLSearchParams) {
  return params.get('sort') === 'oldest' ? 'oldest' : null
}

const SPANS: Record<string, { label: string }> = {
  day: { label: 'Past day' },
  week: { label: 'Past week' },
  month: { label: 'Past month' },
  year: { label: 'Past year' },
}

const STATES: Record<string, string> = {
  analyzed: 'Analyzed',
  waiting: 'Waiting for analysis',
  parked: 'Waiting for a machine or a model server',
  failed: 'Failed',
}

const KINDS: Record<string, string> = {
  image: 'Photos',
  video: 'Videos',
  audio: 'Audio',
  pdf: 'PDFs',
  doc: 'Documents',
  xlsx: 'Spreadsheets',
  email: 'Email',
  calendar: 'Calendars',
  contact: 'Contacts',
  pkpass: 'Passes',
  page: 'Pages',
  data: 'Data files',
  text: 'Text',
  file: 'Other files',
}

const ORDERS = { newest: 'Newest first', oldest: 'Oldest first' }

function inProse(kind: string) {
  const name = KINDS[kind]

  return name === 'PDFs' ? name : name.toLowerCase()
}

function sliceKey(params: URLSearchParams) {
  return SLICE_PARAMS.map((name) => params.get(name) ?? '').join(' ')
}

export interface Slice {
  machineId: string | null
  resourceId: string | null
  analysis: string | null
  kind: string | null
  within: string | null
}

export const NO_SLICE: Slice = {
  machineId: null,
  resourceId: null,
  analysis: null,
  kind: null,
  within: null,
}

export function sliceSet(slice: Slice) {
  return Object.values(slice).some((value) => value !== null)
}

export function sliceInput(slice: Slice): Slice | null {
  return sliceSet(slice) ? slice : null
}

export function mergeSlice(
  base: Slice | null | undefined,
  over: Slice | null | undefined,
): Slice {
  const held: Slice = { ...NO_SLICE, ...(base ?? {}) }

  for (const name of Object.keys(NO_SLICE) as (keyof Slice)[]) {
    const value = over?.[name] ?? null
    if (value !== null) held[name] = value
  }

  if (held.resourceId && over?.resourceId) held.machineId = null

  return held
}

export function sliceParams(slice: Slice) {
  const held = new URLSearchParams()

  if (slice.machineId) held.set('machine', slice.machineId)
  if (slice.resourceId) held.set('resource', slice.resourceId)
  if (slice.analysis) held.set('analysis', slice.analysis)
  if (slice.kind) held.set('kind', slice.kind)
  if (slice.within) held.set('added', slice.within)

  return held
}

export function sliceWords(
  slice: Slice,
  named: (id: string) => string | null,
): string[] {
  const words: string[] = []
  const place = slice.resourceId ?? slice.machineId

  if (slice.kind && KINDS[slice.kind]) words.push(inProse(slice.kind))
  if (place) words.push(`on ${named(place) ?? 'a place that is gone'}`)
  if (slice.analysis && STATES[slice.analysis])
    words.push(STATES[slice.analysis].toLowerCase())
  if (slice.within && SPANS[slice.within])
    words.push(`added in the ${SPANS[slice.within].label.toLowerCase()}`)

  return words
}

export function usePlaceNamer(skip = false) {
  const places = useQuery(PlacesDocument, undefined, { skip })
  const resources = places.data?.resources ?? []

  return (id: string) =>
    resources.find((held) => held.id === id)?.name ??
    resources.find((held) => held.id === id)?.key ??
    null
}

export function useSlice(): { slice: Slice; set: boolean } {
  const [params] = useSearchParams()
  const key = sliceKey(params)

  return useMemo(() => {
    const [machine, resource, analysis, kind, added] = key.split(' ')
    const slice: Slice = {
      machineId: resource ? null : machine || null,
      resourceId: resource || null,
      analysis: analysis in STATES ? analysis : null,
      kind: kind in KINDS ? kind : null,
      within: added in SPANS ? added : null,
    }

    return { slice, set: sliceSet(slice) }
  }, [key])
}

interface Counted {
  key: string
  count: number
}

function tally(counts: readonly Counted[] | undefined) {
  return new Map((counts ?? []).map((held) => [held.key, held.count]))
}

function useFilters() {
  const [params, setParams] = useSearchParams()

  const change = (next: Record<string, string | null>) => {
    const held = new URLSearchParams(params)

    for (const [name, value] of Object.entries(next)) {
      if (value) held.set(name, value)
      else held.delete(name)
    }

    setParams(held)
  }

  const type = typeFrom(params.get('type'))
  const { slice } = useSlice()

  return { params, change, type, slice }
}

const CLEARED = Object.fromEntries(
  ['type', ...LISTING_PARAMS].map((name) => [name, null]),
)

export type Held = ReturnType<typeof useTokens>

export function useTokens() {
  const { params, change, type, slice } = useFilters()
  const place = slice.resourceId ?? slice.machineId
  const named = usePlaceNamer(place === null)
  const tokens: { name: string; shown: string; clear: () => void }[] = []

  if (type)
    tokens.push({
      name: 'type',
      shown: headingOf(type),
      clear: () => change({ type: null }),
    })
  if (slice.kind)
    tokens.push({
      name: 'kind',
      shown: KINDS[slice.kind],
      clear: () => change({ kind: null }),
    })
  if (place)
    tokens.push({
      name: 'place',
      shown: named(place) ?? 'A place that is gone',
      clear: () => change({ machine: null, resource: null }),
    })
  if (slice.within)
    tokens.push({
      name: 'added',
      shown: SPANS[slice.within].label,
      clear: () => change({ added: null }),
    })
  if (slice.analysis)
    tokens.push({
      name: 'analysis',
      shown: STATES[slice.analysis],
      clear: () => change({ analysis: null }),
    })
  if (orderOf(params) && !params.get('q')?.trim())
    tokens.push({
      name: 'sort',
      shown: ORDERS.oldest,
      clear: () => change({ sort: null }),
    })

  return { tokens, clear: () => change(CLEARED) }
}

export function Tokens({
  held,
  children,
}: {
  held: Held
  children?: ReactNode
}) {
  const { tokens, clear } = held

  if (tokens.length === 0 && !children) return null

  return (
    <div className="tokens">
      {tokens.map(({ name, shown, clear: drop }) => (
        <button
          key={name}
          type="button"
          className="token"
          aria-label={`Clear ${shown}`}
          onClick={drop}
        >
          {shown}
          <IconX size={14} stroke={2.4} />
        </button>
      ))}
      {tokens.length > 1 && (
        <button type="button" className="token-act" onClick={clear}>
          Clear all
        </button>
      )}
      {children}
    </div>
  )
}

interface Scope {
  query: string | null
  types: string[] | null
  connectedTo: string | null
  topLevel: boolean
}

export function Filters({
  held,
  views,
  total,
  tools,
  ...scope
}: Scope & {
  held: Held
  views?: ReactNode
  total?: string
  tools?: (close: () => void) => ReactNode
}) {
  const { tokens, clear } = held
  const on = tokens.length
  const { slot, close } = useFilterPage(on, clear)
  const counts = useCounts(scope)

  if (!slot) return null

  return createPortal(
    <>
      <div className="filter-groups">
        {views}
        <Groups {...scope} held={counts} />
        {tools?.(close)}
      </div>
      <div className="filter-foot">
        {total && <span className="filter-total">{total}</span>}
        <button type="button" className="filter-done" onClick={close}>
          Done
        </button>
      </div>
    </>,
    slot,
  )
}

function useCounts({ query, types, connectedTo, topLevel }: Scope) {
  const { type, slice } = useFilters()
  const skip = useFrontDoor().page === null
  const typeable = topLevel || query !== null
  const scope = { query, types, connectedTo, topLevel, ...slice }

  return {
    places: useQuery(PlacesDocument, undefined, { skip }),
    typed: useQuery(TypesDocument, undefined, { skip: skip || !typeable }),
    untyped: useQuery(
      KindCountsDocument,
      { ...scope, types: typeable ? KEPT : null },
      { skip: skip || !type },
    ),
    counts: useQuery(SliceCountsDocument, scope, { skip }),
    states: useQuery(AnalysisCountsDocument, scope, { skip }),
  }
}

type Counts = ReturnType<typeof useCounts>

function Groups({
  query,
  topLevel,
  held: { places, typed, untyped, counts, states },
}: Scope & { held: Counts }) {
  const { params, change, type, slice } = useFilters()
  const typeable = topLevel || query !== null
  const found = counts.data?.sliceCounts
  const where = tally(found?.where)
  const analysis = tally(states.data?.sliceCounts.analysis)
  const kinds = tally(type ? untyped.data?.sliceCounts.kind : found?.kind)
  const spans = tally(found?.when)
  const held = new Map(
    (typed.data?.types ?? []).map((entry) => [entry.type, entry.count]),
  )

  const resources = places.data?.resources ?? []
  const machines = resources.filter((place) => place.type === 'machine')
  const folders = resources.filter(
    (place) =>
      place.type !== 'machine' &&
      ((where.get(place.id) ?? 0) > 0 || slice.resourceId === place.id),
  )
  const holding = (machine: string) =>
    folders.filter((place) => place.machineId === machine)
  const elsewhere = folders.filter(
    (place) => !machines.some((machine) => machine.id === place.machineId),
  )
  const onMachine = (machine: string) =>
    holding(machine).reduce((sum, place) => sum + (where.get(place.id) ?? 0), 0)

  const glyph = (kind: string) => {
    const Glyph = glyphOf(kind)

    return <Glyph size={20} />
  }

  const counted = (label: string, count?: number) =>
    count === undefined ? label : `${label} (${count.toLocaleString()})`
  const named = (place: { name?: string | null; key: string }) =>
    place.name ?? place.key
  const spots = [
    ...machines
      .filter(
        (machine) =>
          holding(machine.id).length > 0 || slice.machineId === machine.id,
      )
      .flatMap((machine) => [
        {
          value: `machine:${machine.id}`,
          label: counted(named(machine), onMachine(machine.id)),
        },
        ...holding(machine.id).map((place) => ({
          value: `resource:${place.id}`,
          label: counted(named(place), where.get(place.id) ?? 0),
        })),
      ]),
    ...elsewhere.map((place) => ({
      value: `resource:${place.id}`,
      label: counted(named(place), where.get(place.id) ?? 0),
    })),
  ]
  const at = slice.resourceId
    ? `resource:${slice.resourceId}`
    : slice.machineId
      ? `machine:${slice.machineId}`
      : ''
  const others = typeable
    ? SHORTS.filter((short) => held.get(TYPE[short]) || type === TYPE[short])
    : []

  return (
    <>
      <Section title="Show">
        <Line
          name="Everything"
          label="Everything"
          icon={<IconLayoutGrid size={20} />}
          on={!type && !slice.kind}
          onClick={() => change({ type: null, kind: null })}
        />
        {Object.entries(KINDS)
          .filter(([key]) => (kinds.get(key) ?? 0) > 0 || slice.kind === key)
          .map(([key, label]) => (
            <Line
              key={key}
              name={label}
              label={label}
              icon={glyph(key)}
              value={(kinds.get(key) ?? 0).toLocaleString()}
              on={slice.kind === key}
              onClick={() => change({ kind: key, type: null })}
            />
          ))}
      </Section>

      {others.length > 0 && (
        <Section title="More kinds">
          {others.map((short) => (
            <Line
              key={short}
              name={headingOf(TYPE[short])}
              label={headingOf(TYPE[short])}
              icon={glyph(TYPE[short])}
              value={
                topLevel
                  ? (held.get(TYPE[short]) ?? 0).toLocaleString()
                  : undefined
              }
              on={type === TYPE[short]}
              onClick={() => change({ type: short, kind: null })}
            />
          ))}
        </Section>
      )}

      <Section label="Narrow it down">
        {query === null && (
          <PickLine
            name="Sort"
            icon={<IconArrowsSort size={20} />}
            value={orderOf(params) ?? 'newest'}
            options={Object.entries(ORDERS).map(([value, label]) => ({
              value,
              label,
            }))}
            onPick={(next) => change({ sort: next === 'oldest' ? next : null })}
          />
        )}
        <PickLine
          name="Added"
          icon={<IconCalendar size={20} />}
          value={slice.within ?? ''}
          options={[
            { value: '', label: 'Any time' },
            ...Object.entries(SPANS).map(([value, span]) => ({
              value,
              label: counted(span.label, spans.get(value)),
            })),
          ]}
          onPick={(next) => change({ added: next || null })}
        />
        {spots.length > 0 && (
          <PickLine
            name="Where"
            icon={<IconFolder size={20} />}
            value={at}
            options={[{ value: '', label: 'Anywhere' }, ...spots]}
            onPick={(next) => {
              const [kind, id] = next.split(':')
              change({
                machine: kind === 'machine' ? id : null,
                resource: kind === 'resource' ? id : null,
              })
            }}
          />
        )}
        <PickLine
          name="Analysis"
          icon={<IconSparkles size={20} />}
          value={slice.analysis ?? ''}
          options={[
            { value: '', label: 'Any analysis' },
            ...Object.entries(STATES).map(([value, label]) => ({
              value,
              label: counted(label, analysis.get(value)),
            })),
          ]}
          onPick={(next) => change({ analysis: next || null })}
        />
      </Section>
    </>
  )
}
