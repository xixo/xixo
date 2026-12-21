import { Popover } from '@mantine/core'
import { useMediaQuery } from '@mantine/hooks'
import type { Account } from '@masks/client'
import {
  IconArrowLeft,
  IconChevronRight,
  IconDatabase,
  IconFilter2,
  IconListCheck,
  IconMail,
  IconMicrophone,
  IconMovie,
  IconMusic,
  IconPhoto,
  IconSettings,
  IconSparkles,
} from '@tabler/icons-react'
import { Link, useLocation, useSearchParams } from 'react-router-dom'
import { FrontCountsDocument } from 'xixo'
import { useQuery } from 'xixo/react'
import { KEPT, toned } from '../looks'
import { Face } from './Face'
import { useFrontDoor } from './FrontDoor'
import { LinkMark, Mark } from './Mark'

type Place =
  'everything' | 'todos' | 'music' | 'videos' | 'podcasts' | 'photos' | 'email'

function placeAt(pathname: string, params: URLSearchParams): Place | undefined {
  for (const place of ['todos', 'music', 'videos', 'podcasts'] as const) {
    if (pathname === `/${place}` || pathname.startsWith(`/${place}/`))
      return place
  }
  if (pathname === '/' && params.get('kind') === 'image') return 'photos'
  if (pathname === '/' && params.get('kind') === 'email') return 'email'
}

const rows = [
  { to: '/ask', name: 'Ask', Icon: IconSparkles },
  { to: '/settings/resources', name: 'Resources', Icon: IconDatabase },
  { to: '/settings/preferences', name: 'Settings', Icon: IconSettings },
]

export function shortCount(count: number) {
  if (count < 1000) return String(count)
  if (count < 999_500) return scaled(count / 1000, 'k')
  return scaled(count / 1_000_000, 'M')
}

function scaled(value: number, unit: string) {
  return `${value >= 9.95 ? Math.round(value) : Math.round(value * 10) / 10}${unit}`
}

export function Front({ account, who }: { account: Account; who: string }) {
  const { pathname } = useLocation()
  const [params] = useSearchParams()
  const { page, setPage, filtersOn, setSlot, clearFilters } = useFrontDoor()
  const close = () => setPage(null)
  const lit = filtersOn ?? 0
  const onPhone = useMediaQuery('(max-width: 640px)')
  const { data } = useQuery(FrontCountsDocument, { types: KEPT })
  const on =
    placeAt(pathname, params) ??
    (pathname === '/' && params.size === 0 ? 'everything' : undefined)
  const counted = (kind: string) =>
    data?.sliceCounts.kind.find((held) => held.key === kind)?.count ?? 0
  const email = counted('email')
  const videos = (data?.movies.length ?? 0) + (data?.tv.length ?? 0)

  const places = [
    {
      key: 'everything',
      tone: 'var(--accent)',
      to: '/',
      name: 'Everything',
      Icon: LinkMark,
      count: undefined,
    },
    {
      key: 'todos',
      tone: 'var(--k-tag)',
      to: '/todos',
      name: 'To do',
      Icon: IconListCheck,
      count: data?.todoLists.reduce((sum, list) => sum + list.openCount, 0),
    },
    {
      key: 'music',
      tone: 'var(--k-audio)',
      to: '/music',
      name: 'Music',
      Icon: IconMusic,
      count: data?.albums.length,
    },
    ...(videos > 0 || on === 'videos'
      ? [
          {
            key: 'videos',
            tone: 'var(--k-video)',
            to: '/videos',
            name: 'Watch',
            Icon: IconMovie,
            count: videos,
          },
        ]
      : []),
    {
      key: 'podcasts',
      tone: 'var(--k-pkpass)',
      to: '/podcasts',
      name: 'Podcasts',
      Icon: IconMicrophone,
      count: data?.podcasts.length,
    },
    {
      key: 'photos',
      tone: 'var(--k-image)',
      to: '/?kind=image',
      name: 'Photos',
      Icon: IconPhoto,
      count: data ? counted('image') : undefined,
    },
    ...(email > 0 || on === 'email'
      ? [
          {
            key: 'email',
            tone: 'var(--k-email)',
            to: '/?kind=email',
            name: 'Email',
            Icon: IconMail,
            count: email,
          },
        ]
      : []),
  ]

  const entries = [
    <div key="places" className="front-tiles">
      {places.map(({ key, tone, to, name, Icon, count }) => (
        <Link
          key={key}
          to={to}
          className="front-tile"
          style={toned(tone)}
          data-on={key === on}
          onClick={close}
          aria-current={key === on ? 'page' : undefined}
        >
          <Icon size={20} />
          <span className="front-count">
            {count === undefined || count === null ? '' : shortCount(count)}
          </span>
          <span className="front-name">{name}</span>
        </Link>
      ))}
    </div>,
    filtersOn !== null && (
      <button
        key="filters"
        type="button"
        className="front-row"
        aria-label={lit > 0 ? `Filters, ${lit} on` : 'Filters'}
        onClick={() => setPage('filters')}
      >
        <IconFilter2 size={24} />
        <span className="front-who">Filters</span>
        {lit > 0 && <span className="front-badge">{lit}</span>}
        <IconChevronRight size={18} className="front-onward" />
      </button>
    ),
    ...rows.map(({ to, name, Icon }) => (
      <Link
        key={to}
        to={to}
        className="front-row"
        aria-current={pathname.startsWith(to) ? 'page' : undefined}
        onClick={close}
      >
        <Icon size={24} />
        <span>{name}</span>
      </Link>
    )),
    <Link
      key="account"
      to="/settings/account"
      className="front-row"
      aria-label={`${who}, account`}
      aria-current={
        pathname.startsWith('/settings/account') ? 'page' : undefined
      }
      onClick={close}
    >
      <Face account={account} size={24} />
      <span className="front-who">{who}</span>
    </Link>,
  ]

  return (
    <Popover
      opened={page !== null}
      onChange={(opened) => !opened && close()}
      position="top-start"
      offset={14}
      radius={18}
      classNames={{ dropdown: 'dock-panel' }}
      trapFocus
      returnFocus
    >
      <Popover.Target>
        <button
          type="button"
          className="mark-link"
          aria-label={
            lit > 0
              ? `Go to, ${lit} ${lit === 1 ? 'filter' : 'filters'} on`
              : 'Go to'
          }
          onClick={() => setPage(page === null ? 'places' : null)}
        >
          <Mark size={32} />
        </button>
      </Popover.Target>
      <Popover.Dropdown p={page === 'filters' ? 0 : 'var(--s3)'}>
        {page === 'filters' ? (
          <section className="filter-panel" aria-label="Filters">
            <header className="filter-head">
              <button
                type="button"
                className="bar-key"
                aria-label="Back"
                onClick={() => setPage('places')}
              >
                <IconArrowLeft size={20} />
              </button>
              <h2>Filters</h2>
              <button
                type="button"
                className="token-act"
                disabled={lit === 0}
                onClick={clearFilters}
              >
                Reset
              </button>
            </header>
            <div ref={setSlot} />
          </section>
        ) : (
          <nav className="front" aria-label="Go to">
            {onPhone ? entries.toReversed() : entries}
          </nav>
        )}
      </Popover.Dropdown>
    </Popover>
  )
}
