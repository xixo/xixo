import { IconPlayerPlayFilled } from '@tabler/icons-react'
import { type ReactNode, useState } from 'react'
import { familyOf, type Looked, lookOf, TYPE, toned } from '../looks'

interface Props {
  url?: string | null
  looked: Looked
  alt: string
  size: number
}

export function Thumb({ url, looked, alt, size }: Props) {
  const [broken, setBroken] = useState<string | null>(null)

  if (url && broken !== url) {
    return (
      <img
        src={url}
        alt={alt}
        width={size}
        height={size}
        loading="lazy"
        className="thumb"
        style={{ width: size, height: size }}
        onError={() => setBroken(url)}
      />
    )
  }

  const { tone, glyph: Glyph } = lookOf(looked)

  return (
    <div
      className="thumb-blank"
      style={{ ...toned(tone), width: size, height: size }}
    >
      <Glyph size={Math.round(size * 0.44)} stroke={2} />
    </div>
  )
}

const PICTURED = new Set(['image', 'video'])

export function Tile({
  url,
  looked,
  title,
  summary,
  foot,
}: {
  url?: string | null
  looked: Looked
  title: string
  summary: ReactNode
  foot: ReactNode
}) {
  const [broken, setBroken] = useState<string | null>(null)
  const { tone, glyph: Glyph } = lookOf(looked)

  if (url && broken !== url) {
    const pictured =
      looked.type === TYPE.file && PICTURED.has(familyOf(looked.mime))

    return (
      <>
        <img
          src={url}
          alt=""
          loading="lazy"
          className="tile-picture"
          onError={() => setBroken(url)}
        />
        {pictured && familyOf(looked.mime) === 'video' && (
          <IconPlayerPlayFilled className="tile-badge" size={16} />
        )}
        <span className="tile-caption" data-quiet={pictured}>
          <span className="tile-title">{title}</span>
          <span className="tile-foot">{foot}</span>
        </span>
      </>
    )
  }

  return (
    <span className="tile-poster" style={toned(tone)}>
      <Glyph className="tile-glyph" size={24} stroke={2} />
      <span className="tile-title">{title}</span>
      {summary}
      <span className="tile-foot">{foot}</span>
    </span>
  )
}
