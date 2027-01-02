import { Button, Group, Loader, Stack, Text } from '@mantine/core'
import {
  IconFilePlus,
  IconFilter2,
  IconFolderPlus,
  IconLayoutList,
  IconLink,
  IconSearch,
  IconSparkles,
  IconTerminal2,
} from '@tabler/icons-react'
import { type KeyboardEvent, useEffect, useRef, useState } from 'react'
import { Link, useNavigate, useParams, useSearchParams } from 'react-router-dom'
import {
  AnalysisProgressedDocument,
  AskCatalogDocument,
  CatalogDocument,
  FeedAnalyzedDocument,
  FeedScheduleDocument,
  FeedsDocument,
  SearchDocument,
  SetSettingDocument,
  SettingsDocument,
} from 'xixo'
import { useQuery, useSubscription } from 'xixo/react'
import { useEndless } from '../hooks/useEndless'
import { useCursor, usePages } from '../hooks/usePages'
import { useTitle } from '../hooks/useTitle'
import { KEPT, pluralOf, TYPE, typeFrom } from '../looks'
import { useAdd } from './Add'
import { PROGRAMS, useAskMachines } from './Ask'
import { Mail, useBySender, useSenders } from './Email'
import { Export } from './Export'
import { Failed } from './Failed'
import { FeedForm } from './FeedForm'
import { FeedHead } from './FeedHead'
import {
  Filters,
  LISTING_PARAMS,
  mergeSlice,
  orderOf,
  Tokens,
  useSlice,
  useTokens,
} from './Filters'
import { Nothing, Pick } from './Grouped'
import { Lost } from './Lost'
import { Move, type Moving } from './Move'
import { type Row, Rows, type View } from './Rows'
import { useAloud, useSay } from './Say'
import { SETUP_SETTING, Setup } from './Setup'
import { useUploads } from './Uploads'
import {
  type Selection,
  selectionOf,
  selectionSet,
  type View as Viewed,
  ViewForm,
} from './ViewForm'
import { Welcome } from './Welcome'

const PAGE = 40

const VIEWS: View[] = ['list', 'cards']

const VIEW_SETTING = 'catalog_view'

const VIEW_NAMES: Record<View, string> = { list: 'List', cards: 'Grid' }

const OPEN = new Set(['queued', 'running'])

function asView(value: string | null | undefined): View {
  return value === 'cards' ? 'cards' : 'list'
}

interface Schedule {
  id: string
  prompt: string
  interval?: number | null
  pausedAt?: string | null
  turns?: number | null
}

interface Feed {
  id: string
  key: string
  title?: string | null
  connectedCount: number
  schedule?: Schedule | null
  view?: Viewed | null
}

function selected(
  type: string | null,
  term: string,
  slice: Selection['slice'],
  feed: Feed | null,
): Selection {
  if (!feed?.view) return { type, term, slice }

  const kept = selectionOf(feed.view)

  return {
    type: type ?? kept.type,
    term: term || kept.term,
    slice: mergeSlice(kept.slice, slice),
  }
}

export function Catalog() {
  const { slug } = useParams()
  const [params] = useSearchParams()
  const type = typeFrom(params.get('type'))
  const term = (params.get('q') ?? '').trim()

  const settings = useQuery(SettingsDocument)
  const feeds = useQuery(FeedsDocument, {})
  const save = useAloud(SetSettingDocument, 'That view could not be kept.')
  const [picked, setPicked] = useState<View | null>(null)

  const held = (key: string) =>
    settings.data?.settings.find((setting) => setting.key === key)?.value
  const stored = held(VIEW_SETTING)
  const setup = !!settings.data && held(SETUP_SETTING) !== 'hidden'
  const view = asView(picked ?? stored)

  const pick = (next: View) => {
    setPicked(next)
    save.execute({ key: VIEW_SETTING, value: next })
  }

  const known = (feeds.data?.feeds.nodes ?? []) as Feed[]
  const here = slug
    ? (known.find((feed) => feed.key === `/${slug}`) ?? null)
    : null

  if (slug && !feeds.data) return <Loader size="sm" color="var(--accent)" />
  if (slug && !here) return <Lost />

  return (
    <Listing
      key={`${slug ?? ''} ${term !== ''}`}
      order={orderOf(params)}
      type={type}
      term={term}
      feed={here}
      feeds={known}
      view={view}
      onPick={pick}
      onChanged={feeds.refetch}
      setup={setup}
      onSetupHidden={settings.refetch}
    />
  )
}

function Listing({
  order,
  type,
  term,
  feed,
  feeds,
  view,
  onPick,
  onChanged,
  setup,
  onSetupHidden,
}: {
  order: string | null
  type: string | null
  term: string
  feed: Feed | null
  feeds: Feed[]
  view: View
  onPick: (next: View) => void
  onChanged: () => void
  setup: boolean
  onSetupHidden: () => void
}) {
  const searching = term.length > 0
  const [doing, setDoing] = useState<Task | null>(null)

  const { slice, set: sliced } = useSlice()
  const asked = JSON.stringify([type, term, slice, order])
  const [cursor, setCursor] = useCursor(asked)
  const held = useTokens()
  const { settledAt } = useUploads()
  const { addedAt } = useAdd()
  const selection = selected(type, term, slice, feed)
  const current: Selection = { type, term, slice }

  const listed = type ? [type] : feed ? null : KEPT
  const catalog = useQuery(
    CatalogDocument,
    {
      types: listed,
      connectedTo: feed?.id ?? null,
      topLevel: !feed,
      ...slice,
      order,
      after: cursor,
      limit: PAGE,
    },
    { skip: searching },
  )
  const found = useQuery(
    SearchDocument,
    {
      query: term,
      types: type ? [type] : KEPT,
      ...slice,
      after: cursor,
      limit: PAGE,
    },
    { skip: !searching },
  )
  const { data: analyzed } = useSubscription(FeedAnalyzedDocument)
  const { data: progressed } = useSubscription(AnalysisProgressedDocument, {})

  const thinking = useQuery(
    FeedScheduleDocument,
    { key: feed?.key ?? '' },
    { skip: !feed },
  )

  const page = searching ? found.data?.search : catalog.data?.feeds
  const [kept, stale] = usePages<Row>(page, cursor, asked)

  const analyses = thinking.data?.feed?.analyses ?? []

  const streamed = progressed?.analysisProgressed?.analysis
  const settled =
    streamed &&
    !OPEN.has(streamed.status) &&
    analyses.some((analysis) => analysis.id === streamed.id)

  useTitle(
    feed
      ? feed.key
      : term
        ? `${term} — search`
        : type
          ? pluralOf(type)
          : slice.kind === 'email'
            ? 'Email'
            : null,
  )

  useEffect(() => {
    if (analyzed?.feedAnalyzed && !searching) catalog.refetch()
  }, [analyzed, searching, catalog.refetch])

  useEffect(() => {
    if ((settledAt || addedAt) && !searching) {
      setCursor(null)
      catalog.refetch()
    }
  }, [settledAt, addedAt, searching, catalog.refetch, setCursor])

  useEffect(() => {
    if (!settled) return

    setCursor(null)
    catalog.refetch()
    thinking.refetch()
  }, [settled, catalog.refetch, thinking.refetch, setCursor])

  const mail = slice.kind === 'email' && !searching && !feed && !type
  const total = searching
    ? (found.data?.search.total ?? null)
    : (page?.total ?? null)
  const loading = searching ? found.loading : catalog.loading
  const error = searching ? found.error : catalog.error
  const rows = error && stale ? [] : kept
  const shelf = mail && rows.length > 0
  const senders = useSenders(shelf)
  const bySender = useBySender() && senders.length > 0
  const next = page?.hasMore ? (page.nextCursor ?? null) : null
  const edge = useEndless(
    () => setCursor(next),
    next !== null && !loading && !error,
  )

  const welcoming =
    !searching &&
    !feed &&
    !type &&
    !sliced &&
    !loading &&
    !error &&
    rows.length === 0

  return (
    <Stack gap="var(--s5)">
      {!searching && !feed && !type && !sliced && setup && !welcoming && (
        <Setup onHidden={onSetupHidden} />
      )}

      {searching && !feed && (
        <div className="panel">
          <AskAbout term={term} />
          <AskHosted term={term} />
        </div>
      )}

      <Filters
        held={held}
        query={searching ? term : null}
        types={searching ? (type ? [type] : KEPT) : listed}
        connectedTo={searching ? null : (feed?.id ?? null)}
        topLevel={!searching && !feed}
        views={feeds.length > 0 && <Shelf feeds={feeds} here={feed} />}
        total={totalled(total, rows.length, searching)}
        picks={
          <Pick
            name="Show items as"
            icon={<IconLayoutList size={18} />}
            value={view}
            options={VIEWS.map((value) => ({
              value,
              label: VIEW_NAMES[value],
            }))}
            onPick={(next) => onPick(next as View)}
          />
        }
        tools={(close) => (
          <Tools
            whole={Boolean(feed && !feed.view)}
            onPick={(next) => {
              close()
              setDoing(next)
            }}
          />
        )}
      />
      <Doing
        doing={doing}
        onClose={() => setDoing(null)}
        selection={!feed || feed.view ? selection : null}
        onChanged={onChanged}
      />

      <Tokens held={held}>
        {!feed && selectionSet(current) && (
          <SaveView selection={current} onChanged={onChanged} />
        )}
      </Tokens>

      {feed && (
        <FeedHead
          feed={feed}
          passes={analyses}
          current={current}
          onChanged={() => {
            onChanged()
            thinking.refetch()
          }}
        />
      )}

      {error && (
        <Failed
          error={error}
          retry={searching ? found.refetch : catalog.refetch}
        />
      )}

      {shelf && <Mail senders={senders} />}

      {!bySender && (
        <Rows
          rows={rows}
          view={view}
          days={!searching && type !== TYPE.tag && type !== TYPE.mime}
          sent={!searching && slice.kind === 'email'}
          bundled={mail}
          more={next !== null}
        />
      )}

      {loading && rows.length === 0 && (
        <Loader size="sm" color="var(--accent)" />
      )}

      {welcoming && <Welcome />}

      {!welcoming && !loading && rows.length === 0 && (
        <Empty searching={searching} sliced={sliced} type={type} feed={feed} />
      )}

      {!bySender && next !== null && (
        <Group justify="center" ref={edge}>
          <Button
            variant="default"
            onClick={() => setCursor(next)}
            loading={loading}
          >
            Load more
          </Button>
        </Group>
      )}
    </Stack>
  )
}

// A feed is a saved way of cutting the catalog, so it sits with the catalog
// rather than in a section of its own.
function Shelf({ feeds, here }: { feeds: Feed[]; here: Feed | null }) {
  const [params] = useSearchParams()

  const kept = new URLSearchParams()
  for (const name of LISTING_PARAMS) {
    const value = params.get(name)
    if (value) kept.set(name, value)
  }
  const carried = kept.toString() ? `?${kept.toString()}` : ''

  return (
    <nav className="shelf" aria-label="Feeds">
      <Link
        to={`/${carried}`}
        className="chip"
        data-on={here === null}
        aria-current={here === null ? 'page' : undefined}
      >
        Everything
      </Link>

      {feeds.map((feed) => (
        <Link
          key={feed.id}
          to={`${feed.key}${carried}`}
          className="chip"
          data-on={feed.id === here?.id}
          aria-current={feed.id === here?.id ? 'page' : undefined}
        >
          {feed.title ?? feed.key}
          {feed.schedule?.pausedAt ? (
            <span className="chip-note">paused</span>
          ) : null}
        </Link>
      ))}
    </nav>
  )
}

function useSaved(onChanged: () => void) {
  const say = useSay()
  const navigate = useNavigate()

  return (saved: string) => {
    say({ text: `${saved} is saved.` })
    onChanged()
    navigate(saved)
  }
}

function SaveView({
  selection,
  onChanged,
}: {
  selection: Selection
  onChanged: () => void
}) {
  const [saving, setSaving] = useState(false)
  const saved = useSaved(onChanged)

  return (
    <>
      <button
        type="button"
        className="token-act"
        onClick={() => setSaving(true)}
      >
        Save this view
      </button>
      <ViewForm
        opened={saving}
        onClose={() => setSaving(false)}
        selection={selection}
        onSaved={saved}
      />
    </>
  )
}

type Task = 'feed' | 'export' | 'move'

function totalled(total: number | null, shown: number, searching: boolean) {
  const count = total ?? shown
  const one = searching ? 'match' : 'item'
  const many = searching ? 'matches' : 'items'

  return `${count.toLocaleString()} ${count === 1 ? one : many}`
}

function Tools({
  whole,
  onPick,
}: {
  whole: boolean
  onPick: (next: Task) => void
}) {
  const tasks: [Task, string][] = [
    ['feed', 'New feed…'],
    ['export', 'Export these…'],
    ['move', 'Move these…'],
  ]

  return tasks
    .filter(([task]) => !whole || task === 'feed')
    .map(([task, name]) => (
      <button
        key={task}
        type="button"
        className="chip"
        onClick={() => onPick(task)}
      >
        {name}
      </button>
    ))
}

function Doing({
  doing,
  onClose,
  selection,
  onChanged,
}: {
  doing: Task | null
  onClose: () => void
  selection: Selection | null
  onChanged: () => void
}) {
  const saved = useSaved(onChanged)
  const moving: Moving | null =
    doing === 'move' && selection ? { kind: 'selection', ...selection } : null

  return (
    <>
      <FeedForm opened={doing === 'feed'} onClose={onClose} onSaved={saved} />
      {selection && (
        <Export
          opened={doing === 'export'}
          onClose={onClose}
          type={selection.type}
          term={selection.term}
          slice={selection.slice}
        />
      )}
      <Move moving={moving} onClose={onClose} />
    </>
  )
}

function backToSearch(event: KeyboardEvent) {
  if (event.key !== 'ArrowUp' && event.key !== 'Escape') return

  event.preventDefault()
  document.querySelector<HTMLInputElement>('.hunt input')?.focus()
}

function AskHosted({ term }: { term: string }) {
  const navigate = useNavigate()
  const { offered } = useAskMachines()

  return offered.map((program) => (
    <button
      key={program}
      type="button"
      className="entry entry-ask"
      onKeyDown={backToSearch}
      onClick={() =>
        navigate(`/ask?with=${program}`, { state: { question: term } })
      }
    >
      <span className="entry-ask-mark">
        <IconTerminal2 size={20} />
      </span>
      <div style={{ minWidth: 0 }}>
        <div className="entry-title">
          Ask {PROGRAMS[program].name} about {term}
        </div>
        <div className="entry-summary">
          Opens {PROGRAMS[program].name} with this question. It goes to{' '}
          {PROGRAMS[program].maker}.
        </div>
      </div>
    </button>
  ))
}

function AskAbout({ term }: { term: string }) {
  const navigate = useNavigate()
  const ask = useAloud(AskCatalogDocument, 'That could not be asked.')

  return (
    <button
      type="button"
      className="entry entry-ask"
      data-ask-row
      disabled={ask.loading}
      onKeyDown={backToSearch}
      onClick={async () => {
        const answered = await ask.execute({ question: term })
        const held = answered?.askCatalog

        if (held) navigate(`/items/${held.feed.id}`)
      }}
    >
      <span className="entry-ask-mark">
        {ask.loading ? (
          <Loader size="xs" color="var(--accent)" />
        ) : (
          <IconSparkles size={20} />
        )}
      </span>
      <div style={{ minWidth: 0 }}>
        <div className="entry-title">Ask about {term}</div>
        <div className="entry-summary">
          Answered from what you keep and the web, and kept as a note you can go
          on asking in.
        </div>
      </div>
    </button>
  )
}

function Empty({
  searching,
  sliced,
  type,
  feed,
}: {
  searching: boolean
  sliced: boolean
  type: string | null
  feed: Feed | null
}) {
  const { add } = useUploads()
  const { open } = useAdd()
  const picker = useRef<HTMLInputElement>(null)
  const folders = useRef<HTMLInputElement>(null)

  if (sliced) {
    return (
      <Nothing icon={IconFilter2} title="Nothing matches these filters">
        Clear one to see more.
      </Nothing>
    )
  }

  if (searching) {
    return (
      <Nothing icon={IconSearch} title="Nothing matches that">
        An item shows up here once xixo has analyzed it, or you wrote a note on
        it.
      </Nothing>
    )
  }

  if (feed) {
    return (
      <Nothing icon={IconSparkles} title="Nothing kept yet">
        What a run connects to this feed shows up here.
      </Nothing>
    )
  }

  return (
    <div
      className="panel"
      style={{ padding: 'var(--s7) var(--s6)', textAlign: 'center' }}
    >
      <div
        style={{
          fontSize: 'var(--t-title)',
          fontWeight: 600,
          letterSpacing: '-0.02em',
          color: 'var(--soft)',
        }}
      >
        {type ? `No ${pluralOf(type)} yet` : 'Nothing kept yet'}
      </div>
      <Text c="dimmed" size="sm" mt="var(--s3)" mx="auto" maw="46ch">
        Drop a file or a whole folder anywhere on this page, paste an address or
        a screenshot, or sync a resource and it will fill up on its own.
      </Text>

      <input
        ref={picker}
        type="file"
        multiple
        hidden
        onChange={(event) => {
          if (event.currentTarget.files) add(event.currentTarget.files)
          event.currentTarget.value = ''
        }}
      />

      <input
        ref={folders}
        type="file"
        multiple
        hidden
        {...{ webkitdirectory: '' }}
        onChange={(event) => {
          if (event.currentTarget.files) add(event.currentTarget.files)
          event.currentTarget.value = ''
        }}
      />

      <Group justify="center" gap="var(--s3)" mt="var(--s5)">
        <Button
          color="brand"
          leftSection={<IconFilePlus size={16} />}
          onClick={() => picker.current?.click()}
        >
          Choose files
        </Button>
        <Button
          variant="default"
          leftSection={<IconFolderPlus size={16} />}
          onClick={() => folders.current?.click()}
        >
          Choose a folder
        </Button>
        <Button
          variant="default"
          leftSection={<IconLink size={16} />}
          onClick={() => open()}
        >
          Add a link or a note
        </Button>
      </Group>
    </div>
  )
}
