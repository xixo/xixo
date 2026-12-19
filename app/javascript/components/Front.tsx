import { IconChecklist, IconMusic, IconPhoto } from '@tabler/icons-react'
import { Link } from 'react-router-dom'
import { FrontCountsDocument } from 'xixo'
import { useQuery } from 'xixo/react'
import { KEPT } from '../looks'

export function Front({ on }: { on?: 'photos' }) {
  const { data } = useQuery(FrontCountsDocument, { types: KEPT })
  const photos =
    data?.sliceCounts.kind.find((held) => held.key === 'image')?.count ?? 0

  const places = [
    {
      key: 'todos',
      to: '/todos',
      name: 'To do',
      Icon: IconChecklist,
      count: data?.todoLists.reduce((sum, list) => sum + list.openCount, 0),
      shown: true,
    },
    {
      key: 'music',
      to: '/music',
      name: 'Music',
      Icon: IconMusic,
      count: data?.albums.length,
      shown: (data?.albums.length ?? 0) > 0,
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
            <Icon size={22} stroke={1.7} />
            <span className="front-name">{name}</span>
            <span className="front-count figure">
              {count?.toLocaleString() ?? ''}
            </span>
          </Link>
        ))}
    </nav>
  )
}
