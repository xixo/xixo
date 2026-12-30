import {
  IconArrowsSort,
  IconCalendar,
  IconFolder,
  IconRestore,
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
import { useShownBefore } from '../hooks/useShownBefore'
import { glyphOf, headingOf, KEPT, SHORTS, TYPE, typeFrom } from '../looks'
import { useFilterPage, useFrontDoor } from './FrontDoor'
import { Pick } from './Grouped'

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

const TILES = 'xixo.front.kinds'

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
  picks,
  tools,
  ...scope
}: Scope & {
  held: Held
  views?: ReactNode
  total?: string
  picks?: ReactNode
  tools?: (close: () => void) => ReactNode
}) {
  const { tokens, clear } = held
  const on = tokens.length
  const { slot, close } = useFilterPage(on)
  const counts = useCounts(scope)

  if (!slot) return null

  return createPortal(
    <>
      {views}
      <Groups {...scope} held={counts} picks={picks} clear={on > 0 && clear} />
      {tools && <div className="shelf">{tools(close)}</div>}
      {total && <span className="filter-total">{total}</span>}
    </>,
    slot,
  )
}

function useCounts({ query, types, connectedTo, topLevel }: Scope) {
  const { type, slice } = useFilters()
  const skip = !useFrontDoor().open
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
  picks,
  clear,
}: Scope & { held: Counts; picks?: ReactNode; clear: false | (() => void) }) {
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

  const counted = (label: string, count?: number) => ({
    label: count === undefined ? label : `${label} (${count.toLocaleString()})`,
    short: label,
  })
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
          ...counted(named(machine), onMachine(machine.id)),
        },
        ...holding(machine.id).map((place) => ({
          value: `resource:${place.id}`,
          ...counted(named(place), where.get(place.id) ?? 0),
        })),
      ]),
    ...elsewhere.map((place) => ({
      value: `resource:${place.id}`,
      ...counted(named(place), where.get(place.id) ?? 0),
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

  const placed = topLevel && query === null ? ['image', 'email'] : []
  const plain = topLevel && query === null && params.size === 0
  const asked =
    counts.data !== undefined && (!typeable || typed.data !== undefined)
  const before = useShownBefore(
    TILES,
    plain && asked
      ? [
          ...Object.keys(KINDS).filter((key) => (kinds.get(key) ?? 0) > 0),
          ...SHORTS.filter((short) => held.get(TYPE[short])),
        ]
      : null,
  )
  const waiting = plain && !asked
  const remembered = SHORTS.filter((short) => before.includes(short))
  const tiles = [
    ...Object.entries(KINDS)
      .filter(
        ([key]) =>
          !placed.includes(key) &&
          (waiting
            ? before.includes(key)
            : (kinds.get(key) ?? 0) > 0 || slice.kind === key),
      )
      .map(([key, name]) => ({
        key,
        name,
        glyph: key,
        on: slice.kind === key,
        pick: () =>
          change({ kind: slice.kind === key ? null : key, type: null }),
      })),
    ...(waiting ? remembered : others).map((short) => ({
      key: TYPE[short],
      name: headingOf(TYPE[short]),
      glyph: TYPE[short],
      on: type === TYPE[short],
      pick: () =>
        change({ type: type === TYPE[short] ? null : short, kind: null }),
    })),
  ]

  return (
    <>
      {tiles.length > 0 && (
        <div className="front-tiles">
          {tiles.map(({ key, name, glyph, on, pick }) => {
            const Glyph = glyphOf(glyph)

            return (
              <button
                key={key}
                type="button"
                className="front-tile"
                data-on={on}
                aria-pressed={on}
                onClick={pick}
              >
                <Glyph size={20} />
                <span className="front-name">{name}</span>
              </button>
            )
          })}
        </div>
      )}

      <div className="front-picks">
        {query === null && (
          <Pick
            name="Sort"
            icon={<IconArrowsSort size={18} />}
            value={orderOf(params) ?? 'newest'}
            on={orderOf(params) !== null}
            options={Object.entries(ORDERS).map(([value, label]) => ({
              value,
              label,
            }))}
            onPick={(next) => change({ sort: next === 'oldest' ? next : null })}
          />
        )}
        <Pick
          name="Added"
          icon={<IconCalendar size={18} />}
          value={slice.within ?? ''}
          on={slice.within !== null}
          options={[
            { value: '', label: 'Any time' },
            ...Object.entries(SPANS).map(([value, span]) => ({
              value,
              ...counted(span.label, spans.get(value)),
            })),
          ]}
          onPick={(next) => change({ added: next || null })}
        />
        {spots.length > 0 && (
          <Pick
            name="Where"
            icon={<IconFolder size={18} />}
            value={at}
            on={at !== ''}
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
        <Pick
          name="Analysis"
          icon={<IconSparkles size={18} />}
          value={slice.analysis ?? ''}
          on={slice.analysis !== null}
          options={[
            { value: '', label: 'Any analysis' },
            ...Object.entries(STATES).map(([value, label]) => ({
              value,
              ...counted(label, analysis.get(value)),
            })),
          ]}
          onPick={(next) => change({ analysis: next || null })}
        />
        {picks}
        {clear && (
          <button type="button" className="pick" onClick={clear}>
            <IconRestore size={18} />
            <span className="pick-shown">Reset</span>
          </button>
        )}
      </div>
    </>
  )
}
