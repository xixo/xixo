import {
  IconListCheck,
  IconMicrophone,
  IconMusic,
  IconPhoto,
} from '@tabler/icons-react'
import { Link, useLocation, useSearchParams } from 'react-router-dom'
import { FrontCountsDocument } from 'xixo'
import { useQuery } from 'xixo/react'
import { KEPT, typeFrom } from '../looks'

export function Front() {
  const { pathname } = useLocation()
  const [params] = useSearchParams()

  for (const on of ['music', 'podcasts'] as const) {
    if (pathname === `/${on}`) return <Tiles on={on} />
    if (pathname.startsWith(`/${on}/`)) return <Tiles on={on} inside />
  }
  if (pathname !== '/') return null
  if (params.get('q')?.trim() || typeFrom(params.get('type'))) return null

  return <Tiles on={params.get('kind') === 'image' ? 'photos' : undefined} />
}

function Tiles({
  on,
  inside = false,
}: {
  on?: 'music' | 'podcasts' | 'photos'
  inside?: boolean
}) {
  const { data } = useQuery(FrontCountsDocument, { types: KEPT })
  const photos =
    data?.sliceCounts.kind.find((held) => held.key === 'image')?.count ?? 0

  const places = [
    {
      key: 'todos',
      to: '/todos',
      name: 'To do',
      Icon: IconListCheck,
      count: data?.todoLists.reduce((sum, list) => sum + list.openCount, 0),
      shown: true,
    },
    {
      key: 'music',
      to: on === 'music' && !inside ? '/' : '/music',
      name: 'Music',
      Icon: IconMusic,
      count: data?.albums.length,
      shown: on === 'music' || (data?.albums.length ?? 0) > 0,
    },
    {
      key: 'podcasts',
      to: on === 'podcasts' && !inside ? '/' : '/podcasts',
      name: 'Podcasts',
      Icon: IconMicrophone,
      count: data?.podcasts.length,
      shown: true,
    },
    {
      key: 'photos',
      to: on === 'photos' ? '/' : '/?kind=image',
      name: 'Photos',
      Icon: IconPhoto,
      count: data ? photos : undefined,
      shown: on === 'photos' || photos > 0,
    },
  ]

  return (
    <nav className="front" aria-label="Go to">
      {places
        .filter((place) => place.shown)
        .map(({ key, to, name, Icon, count }) => (
          <Link
            key={key}
            to={to}
            className="front-tile"
            data-on={key === on}
            aria-current={key === on ? 'page' : undefined}
          >
            <Icon size={24} />
            <span className="front-name">{name}</span>
            <span className="front-count">{count?.toLocaleString() ?? ''}</span>
          </Link>
        ))}
    </nav>
  )
}
