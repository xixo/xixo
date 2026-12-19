import { Button, Group, Loader, Menu, Stack, Text } from '@mantine/core'
import {
  IconArrowsMove,
  IconDots,
  IconFilePlus,
  IconFolderPlus,
  IconLayoutGrid,
  IconLayoutList,
  IconLink,
  IconPackageExport,
  IconPlus,
  IconSparkles,
} from '@tabler/icons-react'
import { useEffect, useRef, useState } from 'react'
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
import { usePages } from '../hooks/usePages'
import { useTitle } from '../hooks/useTitle'
import { KEPT, pluralOf, type Short, TYPE } from '../looks'
import { useAdd } from './Add'
import { Export } from './Export'
import { Failed } from './Failed'
import { FeedForm } from './FeedForm'
import { FeedHead } from './FeedHead'
import {
  Filters,
  mergeSlice,
  SLICE_PARAMS,
  sliceKey,
  Tokens,
  useSlice,
} from './Filters'
import { Front } from './Front'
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

const PAGE = 40

const VIEWS: View[] = ['list', 'cards']

const VIEW_SETTING = 'catalog_view'

const VIEW_ICONS = { list: IconLayoutList, cards: IconLayoutGrid }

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
      asked={`${type ?? ''} ${term} ${sliceKey(params)} ${params.get('sort') ?? ''}`}
      oldest={params.get('sort') === 'oldest'}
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

function typeFrom(given: string | null): string | null {
  return given && given in TYPE ? TYPE[given as Short] : null
}

function Listing({
  asked,
  oldest,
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
  asked: string
  oldest: boolean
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

  const [cursor, setCursor] = useState<string | null>(null)
  const [listing, setListing] = useState(asked)

  if (listing !== asked) {
    setListing(asked)
    setCursor(null)
  }

  const { settledAt } = useUploads()
  const { addedAt } = useAdd()
  const { slice, set: sliced } = useSlice()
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
      order: oldest ? 'oldest' : null,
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
  const [kept] = usePages<Row>(page, cursor)
  const [landed, setLanded] = useState({ page, asked })

  if (landed.page !== page) setLanded({ page, asked })

  const analyses = thinking.data?.feed?.analyses ?? []

  const streamed = progressed?.analysisProgressed?.analysis
  const settled =
    streamed &&
    !OPEN.has(streamed.status) &&
    analyses.some((analysis) => analysis.id === streamed.id)

  useTitle(
    feed ? feed.key : term ? `${term} — search` : type ? pluralOf(type) : null,
  )

  useEffect(() => {
    if (analyzed?.feedAnalyzed && !searching) catalog.refetch()
  }, [analyzed, searching, catalog.refetch])

  useEffect(() => {
    if ((settledAt || addedAt) && !searching) {
      setCursor(null)
      catalog.refetch()
    }
  }, [settledAt, addedAt, searching, catalog.refetch])

  useEffect(() => {
    if (!settled) return

    setCursor(null)
    catalog.refetch()
    thinking.refetch()
  }, [settled, catalog.refetch, thinking.refetch])

  const total = searching
    ? (found.data?.search.total ?? null)
    : (page?.total ?? null)
  const loading = searching ? found.loading : catalog.loading
  const error = searching ? found.error : catalog.error
  const rows = error && landed.asked !== asked ? [] : kept
  const next = page?.hasMore ? (page.nextCursor ?? null) : null
  const edge = useEndless(
    () => setCursor(next),
    next !== null && !loading && !error,
  )

  return (
    <Stack gap="var(--s5)">
      {!searching && !feed && !type && (
        <Front on={slice.kind === 'image' ? 'photos' : undefined} />
      )}

      {!searching && !feed && !type && !sliced && setup && (
        <Setup onHidden={onSetupHidden} />
      )}

      {searching && !feed && (
        <div className="panel">
          <AskAbout term={term} />
        </div>
      )}

      <div className="catalog-head">
        <div className="catalog-bar">
          {feeds.length > 0 && <Shelf feeds={feeds} here={feed} />}

          <div className="catalog-total">
            {searching ? (
              <>
                <span className="figure">{rows.length.toLocaleString()}</span>
                {total !== null && total > rows.length && (
                  <>
                    {' of '}
                    <span className="figure">{total.toLocaleString()}</span>
                  </>
                )}{' '}
                {total === 1 ? 'match' : 'matches'}
                {type ? ` among ${pluralOf(type)}` : ''}
              </>
            ) : (
              <>
                <span className="figure">
                  {(total ?? rows.length).toLocaleString()}
                </span>{' '}
                {type
                  ? pluralOf(type)
                  : (total ?? rows.length) === 1
                    ? 'item'
                    : 'items'}
                {total === null && page?.hasMore ? ' so far' : ''}
                {feed
                  ? feed.view
                    ? ' in this view'
                    : ' kept by this feed'
                  : ''}
              </>
            )}
          </div>

          <div className="catalog-tools">
            <Filters
              query={searching ? term : null}
              types={searching ? (type ? [type] : KEPT) : listed}
              connectedTo={searching ? null : (feed?.id ?? null)}
              topLevel={!searching && !feed}
            />
            <Switcher view={view} onPick={onPick} />
            <Tools
              selection={!feed || feed.view ? selection : null}
              onChanged={onChanged}
            />
          </div>
        </div>

        <Tokens>
          {!feed && selectionSet(current) && (
            <SaveView selection={current} onChanged={onChanged} />
          )}
        </Tokens>
      </div>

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

      <Rows
        rows={rows}
        view={view}
        days={!searching && type !== TYPE.tag && type !== TYPE.mime}
      />

      {loading && rows.length === 0 && (
        <Loader size="sm" color="var(--accent)" />
      )}

      {!loading && rows.length === 0 && (
        <Empty searching={searching} sliced={sliced} type={type} feed={feed} />
      )}

      {next !== null && (
        <Group justify="center" ref={edge}>
          <Button
            variant="default"
            radius="xl"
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
  for (const name of [...SLICE_PARAMS, 'sort']) {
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

function Tools({
  selection,
  onChanged,
}: {
  selection: Selection | null
  onChanged: () => void
}) {
  const [making, setMaking] = useState(false)
  const [exporting, setExporting] = useState(false)
  const [moving, setMoving] = useState<Moving | null>(null)
  const saved = useSaved(onChanged)

  return (
    <>
      <FeedForm
        opened={making}
        onClose={() => setMaking(false)}
        onSaved={saved}
      />
      {selection && (
        <Export
          opened={exporting}
          onClose={() => setExporting(false)}
          type={selection.type}
          term={selection.term}
          slice={selection.slice}
        />
      )}
      <Move moving={moving} onClose={() => setMoving(null)} />

      <Menu position="bottom-end" width={210}>
        <Menu.Target>
          <button type="button" className="round" aria-label="More">
            <IconDots size={18} stroke={2} />
          </button>
        </Menu.Target>
        <Menu.Dropdown>
          <Menu.Item
            leftSection={<IconPlus size={16} stroke={2} />}
            onClick={() => setMaking(true)}
          >
            New feed…
          </Menu.Item>
          {selection && (
            <>
              <Menu.Item
                leftSection={<IconPackageExport size={16} stroke={2} />}
                onClick={() => setExporting(true)}
              >
                Export these…
              </Menu.Item>
              <Menu.Item
                leftSection={<IconArrowsMove size={16} stroke={2} />}
                onClick={() => setMoving({ kind: 'selection', ...selection })}
              >
                Move these…
              </Menu.Item>
            </>
          )}
        </Menu.Dropdown>
      </Menu>
    </>
  )
}

function Switcher({
  view,
  onPick,
}: {
  view: View
  onPick: (next: View) => void
}) {
  return (
    <div className="switcher">
      {VIEWS.map((value) => {
        const Icon = VIEW_ICONS[value]

        return (
          <button
            key={value}
            type="button"
            data-on={view === value}
            aria-pressed={view === value}
            aria-label={value === 'cards' ? 'Cards' : 'List'}
            onClick={() => onPick(value)}
          >
            <Icon size={18} stroke={2} />
          </button>
        )
      })}
    </div>
  )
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
      onKeyDown={(event) => {
        if (event.key !== 'ArrowUp' && event.key !== 'Escape') return

        event.preventDefault()
        document.querySelector<HTMLInputElement>('.hunt input')?.focus()
      }}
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
          <IconSparkles size={20} stroke={2} />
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
      <Text c="dimmed" size="sm">
        Nothing matches these filters. Clear one to see more.
      </Text>
    )
  }

  if (searching) {
    return (
      <Text c="dimmed" size="sm">
        Nothing matches that yet. An item turns up here once it has been
        analyzed or you have written a note on it, so anything still waiting on
        both will not.
      </Text>
    )
  }

  if (feed) {
    return (
      <div className="panel" style={{ padding: 'var(--s6)' }}>
        <Text c="dimmed" size="sm">
          Nothing kept yet. What a run connects to this feed shows up here.
        </Text>
      </div>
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
          radius="xl"
          color="brand"
          leftSection={<IconFilePlus size={16} />}
          onClick={() => picker.current?.click()}
        >
          Choose files
        </Button>
        <Button
          radius="xl"
          variant="default"
          leftSection={<IconFolderPlus size={16} />}
          onClick={() => folders.current?.click()}
        >
          Choose a folder
        </Button>
        <Button
          radius="xl"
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
