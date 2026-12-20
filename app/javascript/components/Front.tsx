import { Popover } from '@mantine/core'
import type { Account } from '@masks/client'
import {
  IconLayoutGrid,
  IconListCheck,
  IconMicrophone,
  IconMusic,
  IconPhoto,
  IconSettings,
} from '@tabler/icons-react'
import { useState } from 'react'
import { Link, useLocation, useSearchParams } from 'react-router-dom'
import { FrontCountsDocument } from 'xixo'
import { useQuery } from 'xixo/react'
import { KEPT } from '../looks'
import { Face } from './Face'
import { Mark } from './Mark'

type Place = 'todos' | 'music' | 'podcasts' | 'photos'

function placeAt(pathname: string, params: URLSearchParams): Place | undefined {
  for (const place of ['todos', 'music', 'podcasts'] as const) {
    if (pathname === `/${place}` || pathname.startsWith(`/${place}/`))
      return place
  }
  if (pathname === '/' && params.get('kind') === 'image') return 'photos'
}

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
  const [open, setOpen] = useState(false)
  const { data } = useQuery(FrontCountsDocument, { types: KEPT })
  const on = placeAt(pathname, params)
  const photos =
    data?.sliceCounts.kind.find((held) => held.key === 'image')?.count ?? 0

  const places = [
    {
      key: 'todos',
      to: '/todos',
      name: 'To do',
      Icon: IconListCheck,
      count: data?.todoLists.reduce((sum, list) => sum + list.openCount, 0),
    },
    {
      key: 'music',
      to: '/music',
      name: 'Music',
      Icon: IconMusic,
      count: data?.albums.length,
    },
    {
      key: 'podcasts',
      to: '/podcasts',
      name: 'Podcasts',
      Icon: IconMicrophone,
      count: data?.podcasts.length,
    },
    {
      key: 'photos',
      to: '/?kind=image',
      name: 'Photos',
      Icon: IconPhoto,
      count: data ? photos : undefined,
    },
  ]

  return (
    <Popover
      opened={open}
      onChange={setOpen}
      position="top-start"
      offset={14}
      radius={18}
      width="min(420px, calc(100vw - 24px))"
      trapFocus
      returnFocus
    >
      <Popover.Target>
        <button
          type="button"
          className="mark-link"
          aria-label="Go to"
          onClick={() => setOpen((was) => !was)}
        >
          <Mark size={32} />
        </button>
      </Popover.Target>
      <Popover.Dropdown p="var(--s3)">
        <nav className="front" aria-label="Go to">
          {places.map(({ key, to, name, Icon, count }) => (
            <Link
              key={key}
              to={to}
              className="front-tile"
              data-on={key === on}
              onClick={() => setOpen(false)}
              aria-current={key === on ? 'page' : undefined}
            >
              <Icon size={24} />
              <span className="front-name">{name}</span>
              <span className="front-count">
                {count === undefined || count === null ? '' : shortCount(count)}
              </span>
            </Link>
          ))}
          <Link to="/" className="front-row" onClick={() => setOpen(false)}>
            <IconLayoutGrid size={24} />
            <span>Everything</span>
          </Link>
          <Link
            to="/settings"
            className="front-row"
            aria-label={`${who} — settings`}
            aria-current={pathname.startsWith('/settings') ? 'page' : undefined}
            onClick={() => setOpen(false)}
          >
            <Face account={account} size={24} />
            <span className="front-who">{who}</span>
            <IconSettings size={18} />
          </Link>
        </nav>
      </Popover.Dropdown>
    </Popover>
  )
}
