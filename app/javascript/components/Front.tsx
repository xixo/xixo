import { Popover } from '@mantine/core'
import type { Account } from '@masks/client'
import {
  IconDatabase,
  IconListCheck,
  IconMail,
  IconMicrophone,
  IconMovie,
  IconMusic,
  IconPhoto,
  IconSettings,
  IconSparkles,
  IconSwitchHorizontal,
} from '@tabler/icons-react'
import { Link, useLocation, useSearchParams } from 'react-router-dom'
import { FrontCountsDocument } from 'xixo'
import { useQuery } from 'xixo/react'
import { useShownBefore } from '../hooks/useShownBefore'
import { KEPT } from '../looks'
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
  if (pathname.startsWith('/email/')) return 'email'
}

const rows = [
  { to: '/ask', name: 'Ask', Icon: IconSparkles },
  { to: '/settings/resources', name: 'Resources', Icon: IconDatabase },
  { to: '/settings/preferences', name: 'Settings', Icon: IconSettings },
]

const SHOWN = 'xixo.front.shown'

export function Front({ account, who }: { account: Account; who: string }) {
  const { pathname } = useLocation()
  const [params] = useSearchParams()
  const { open, setOpen, filtersOn, setSlot } = useFrontDoor()
  const close = () => setOpen(false)
  const lit = filtersOn ?? 0
  const { data } = useQuery(FrontCountsDocument, { types: KEPT })
  const on =
    placeAt(pathname, params) ??
    (pathname === '/' && params.size === 0 ? 'everything' : undefined)
  const counted = (kind: string) =>
    data?.sliceCounts.kind.find((held) => held.key === kind)?.count ?? 0
  const email = counted('email')
  const shown = useShownBefore(
    SHOWN,
    data
      ? [
          ...(data.movies.length + data.tv.length > 0 ? ['videos'] : []),
          ...(email > 0 ? ['email'] : []),
        ]
      : null,
  )
  const watch = shown.includes('videos')
  const mail = shown.includes('email')

  const places = [
    {
      key: 'everything',
      to: '/',
      name: 'Everything',
      Icon: LinkMark,
    },
    {
      key: 'todos',
      to: '/todos',
      name: 'To do',
      Icon: IconListCheck,
    },
    {
      key: 'music',
      to: '/music',
      name: 'Music',
      Icon: IconMusic,
    },
    ...(watch || on === 'videos'
      ? [
          {
            key: 'videos',
            to: '/videos',
            name: 'Watch',
            Icon: IconMovie,
          },
        ]
      : []),
    {
      key: 'podcasts',
      to: '/podcasts',
      name: 'Podcasts',
      Icon: IconMicrophone,
    },
    {
      key: 'photos',
      to: '/?kind=image',
      name: 'Photos',
      Icon: IconPhoto,
    },
    ...(mail || on === 'email'
      ? [
          {
            key: 'email',
            to: '/?kind=email',
            name: 'Email',
            Icon: IconMail,
          },
        ]
      : []),
  ]

  return (
    <Popover
      opened={open}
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
          onClick={() => setOpen(!open)}
        >
          <Mark size={32} />
        </button>
      </Popover.Target>
      <Popover.Dropdown p="var(--s3)">
        <nav className="front" aria-label="Go to">
          <div className="front-tiles">
            {places.map(({ key, to, name, Icon }) => (
              <Link
                key={key}
                to={to}
                className="front-tile"
                data-on={key === on}
                onClick={close}
                aria-current={key === on ? 'page' : undefined}
              >
                <Icon size={20} />
                <span className="front-name">{name}</span>
              </Link>
            ))}
          </div>
          {filtersOn !== null && (
            <section
              ref={setSlot}
              className="front-filters"
              aria-label="Filters"
            />
          )}
          {data?.tenant?.frontDoorUrl && (
            <a
              href={data.tenant.frontDoorUrl}
              className="front-row front-switch"
              title="Switch xixo"
              aria-label={`Switch xixo, now ${data.tenant.name}`}
            >
              <IconSwitchHorizontal size={22} />
              <span className="front-who">{data.tenant.name}</span>
            </a>
          )}
          <div className="front-foot">
            <Link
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
            </Link>
            {rows.map(({ to, name, Icon }) => (
              <Link
                key={to}
                to={to}
                className="front-key"
                aria-label={name}
                title={name}
                aria-current={pathname.startsWith(to) ? 'page' : undefined}
                onClick={close}
              >
                <Icon size={22} />
              </Link>
            ))}
          </div>
        </nav>
      </Popover.Dropdown>
    </Popover>
  )
}
