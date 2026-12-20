import { Popover, UnstyledButton } from '@mantine/core'
import {
  IconCheck,
  IconFilter2,
  IconFolder,
  IconLayoutGrid,
  IconServer,
  IconWorld,
  IconX,
} from '@tabler/icons-react'
import { type ReactNode, useMemo, useState } from 'react'
import { useSearchParams } from 'react-router-dom'
import {
  KindCountsDocument,
  PlacesDocument,
  SliceCountsDocument,
  TypesDocument,
} from 'xixo'
import { useQuery } from 'xixo/react'
import { glyphOf, headingOf, KEPT, SHORTS, TYPE, typeFrom } from '../looks'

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
  const [open, setOpen] = useState(false)
  const { tokens, clear } = held
  const on = tokens.length

  return (
    <Popover
      opened={open}
      onChange={setOpen}
      position="top-start"
      offset={14}
      trapFocus
      returnFocus
      width="min(820px, calc(100vw - 32px))"
    >
      <Popover.Target>
        <button
          type="button"
          className="bar-key"
          data-on={on > 0}
          aria-label={on > 0 ? `Filters, ${on} on` : 'Filters'}
          onClick={() => setOpen((was) => !was)}
        >
          <IconFilter2 size={22} />
        </button>
      </Popover.Target>
      <Popover.Dropdown p={0} className="filter-panel" aria-label="Filters">
        {views}
        <div className="filter-groups">
          <Groups {...scope} />
        </div>
        <div className="filter-foot">
          <button
            type="button"
            className="token-act"
            disabled={on === 0}
            onClick={clear}
          >
            Reset
          </button>
          {total && <span className="filter-total">{total}</span>}
          {tools?.(() => setOpen(false))}
          <button
            type="button"
            className="filter-done"
            onClick={() => setOpen(false)}
          >
            Done
          </button>
        </div>
      </Popover.Dropdown>
    </Popover>
  )
}

function Groups({ query, types, connectedTo, topLevel }: Scope) {
  const { params, change, type, slice } = useFilters()
  const places = useQuery(PlacesDocument)
  const typeable = topLevel || query !== null
  const typed = useQuery(TypesDocument, undefined, { skip: !typeable })
  const untyped = useQuery(
    KindCountsDocument,
    {
      query,
      types: typeable ? KEPT : null,
      connectedTo,
      topLevel,
      ...slice,
    },
    { skip: !type },
  )
  const counts = useQuery(SliceCountsDocument, {
    query,
    types,
    connectedTo,
    topLevel,
    ...slice,
  })

  const found = counts.data?.sliceCounts
  const where = tally(found?.where)
  const analysis = tally(found?.analysis)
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

  const folder = (place: {
    id: string
    name?: string | null
    key: string
    machineId?: string | null
  }) => (
    <Choice
      key={place.id}
      label={place.name ?? place.key}
      icon={<IconFolder size={18} />}
      count={where.get(place.id) ?? 0}
      on={slice.resourceId === place.id}
      onClick={() => change({ resource: place.id, machine: null })}
    />
  )

  const glyph = (kind: string) => {
    const Glyph = glyphOf(kind)

    return <Glyph size={18} />
  }

  return (
    <>
      <Section title="Show">
        <Choice
          label="Everything"
          icon={<IconLayoutGrid size={18} />}
          on={!type && !slice.kind}
          onClick={() => change({ type: null, kind: null })}
        />
        {Object.entries(KINDS)
          .filter(([key]) => (kinds.get(key) ?? 0) > 0 || slice.kind === key)
          .map(([key, label]) => (
            <Choice
              key={key}
              label={label}
              icon={glyph(key)}
              count={kinds.get(key) ?? 0}
              on={slice.kind === key}
              onClick={() => change({ kind: key, type: null })}
            />
          ))}
        {typeable &&
          SHORTS.filter(
            (short) => held.get(TYPE[short]) || type === TYPE[short],
          ).map((short) => (
            <Choice
              key={short}
              label={headingOf(TYPE[short])}
              icon={glyph(TYPE[short])}
              count={topLevel ? (held.get(TYPE[short]) ?? 0) : undefined}
              on={type === TYPE[short]}
              onClick={() => change({ type: short, kind: null })}
            />
          ))}
      </Section>

      <Section title="Where">
        <Choice
          label="Anywhere"
          icon={<IconWorld size={18} />}
          on={!slice.machineId && !slice.resourceId}
          onClick={() => change({ machine: null, resource: null })}
        />
        {machines
          .filter(
            (machine) =>
              holding(machine.id).length > 0 || slice.machineId === machine.id,
          )
          .map((machine) => (
            <div key={machine.id} className="choice-nest">
              <Choice
                label={machine.name ?? machine.key}
                icon={<IconServer size={18} />}
                count={onMachine(machine.id)}
                on={slice.machineId === machine.id}
                onClick={() => change({ machine: machine.id, resource: null })}
              />
              {holding(machine.id).map(folder)}
            </div>
          ))}
        {elsewhere.map(folder)}
      </Section>

      <div className="filter-column">
        <Section title="Added">
          <Choice
            label="Any time"
            on={!slice.within}
            onClick={() => change({ added: null })}
          />
          {Object.entries(SPANS).map(([key, span]) => (
            <Choice
              key={key}
              label={span.label}
              count={spans.get(key) ?? 0}
              on={slice.within === key}
              onClick={() => change({ added: key })}
            />
          ))}
        </Section>

        <Section title="Analysis">
          <Choice
            label="Any analysis"
            on={!slice.analysis}
            onClick={() => change({ analysis: null })}
          />
          {Object.entries(STATES).map(([key, label]) => (
            <Choice
              key={key}
              label={label}
              count={analysis.get(key) ?? 0}
              on={slice.analysis === key}
              onClick={() => change({ analysis: key })}
            />
          ))}
        </Section>

        {query === null && (
          <Section title="Sort">
            {Object.entries(ORDERS).map(([key, label]) => (
              <Choice
                key={key}
                label={label}
                on={(orderOf(params) ?? 'newest') === key}
                onClick={() => change({ sort: key === 'oldest' ? key : null })}
              />
            ))}
          </Section>
        )}
      </div>
    </>
  )
}

function Section({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section aria-label={title}>
      <h3 className="label filter-title">{title}</h3>
      {children}
    </section>
  )
}

function Choice({
  label,
  icon,
  count,
  on,
  onClick,
}: {
  label: string
  icon?: ReactNode
  count?: number
  on: boolean
  onClick: () => void
}) {
  return (
    <UnstyledButton
      className="choice"
      data-on={on}
      aria-pressed={on}
      aria-label={label}
      onClick={onClick}
    >
      {icon}
      <span className="choice-name">{label}</span>
      {count !== undefined && (
        <span className="choice-count">{count.toLocaleString()}</span>
      )}
      <IconCheck className="choice-check" size={16} stroke={2.6} aria-hidden />
    </UnstyledButton>
  )
}
