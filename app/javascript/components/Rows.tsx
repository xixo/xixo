import { Checkbox } from '@mantine/core'
import { memo } from 'react'
import { Link } from 'react-router-dom'
import type { RowFragment } from 'xixo'
import { hrefFor, lookOf } from '../looks'
import { dated, dayOf } from '../when'
import {
  digestOf,
  EmailBundle,
  EmailCard,
  EmailCopy,
  EmailSide,
  Initials,
  type MailLine,
} from './EmailRow'
import { Thumb, Tile } from './Thumb'

export type Row = RowFragment

export type View = 'list' | 'cards'

interface Pick {
  chosen: ReadonlySet<string>
  toggle: (id: string) => void
  pickable: (row: Row) => boolean
}

function Within({ row }: { row: Row }) {
  if (!row.parent) return null

  return (
    <div className="entry-within">in {row.parent.title ?? row.parent.key}</div>
  )
}

function Gist({ row, className }: { row: Row; className: string }) {
  if (row.summary) return <div className={className}>{row.summary}</div>
  if (row.staged)
    return <div className={className}>Waiting for somewhere to live</div>
  if (!row.analyzedAt && row.type === 'xixo:file') {
    return (
      <div className={className}>{row.unsummarized ?? 'Not analyzed yet'}</div>
    )
  }

  return null
}

function Side({ row }: { row: Row }) {
  return (
    <span className="entry-side">
      <span className="entry-kind">{lookOf(row).label}</span>
      <time className="entry-when" dateTime={row.createdAt}>
        {dated(row.createdAt)}
      </time>
    </span>
  )
}

function named(row: Row) {
  return row.title ?? row.key ?? 'Untitled'
}

interface Group {
  key: string
  title: string | null
  rows: Row[]
}

function grouped(
  rows: Row[],
  named: ((at: string) => string) | null,
  sent: boolean,
) {
  const groups: Group[] = []

  for (const row of rows) {
    const at = (sent && row.email?.sentAt) || row.createdAt
    const title = named?.(at) ?? null
    const last = groups.at(-1)

    if (last?.title === title) last.rows.push(row)
    else groups.push({ key: row.id, title, rows: [row] })
  }

  return groups
}

function lined(rows: Row[], bundled: boolean): MailLine<Row>[] {
  return bundled ? digestOf(rows) : rows.map((row) => ({ key: row.id, row }))
}

export const Rows = memo(function Rows({
  rows,
  view = 'list',
  pick,
  days = false,
  sent = false,
  bundled = false,
  more = false,
}: {
  rows: Row[]
  view?: View
  pick?: Pick
  days?: boolean
  sent?: boolean
  bundled?: boolean
  more?: boolean
}) {
  if (rows.length === 0) return null

  if (view === 'cards') {
    return (
      <div className="mosaic">
        {rows.map((row) =>
          row.email ? (
            <Link
              key={row.id}
              to={hrefFor(row)}
              className="mail-card"
              title={named(row)}
            >
              <EmailCard row={row} email={row.email} />
            </Link>
          ) : (
            <Link
              key={row.id}
              to={hrefFor(row)}
              className="tile"
              title={named(row)}
            >
              <Tile
                url={row.thumbnailUrl}
                looked={row}
                title={named(row)}
                summary={<Gist row={row} className="tile-summary" />}
                foot={
                  <>
                    <Within row={row} />
                    <Side row={row} />
                  </>
                }
              />
            </Link>
          ),
        )}
      </div>
    )
  }

  const groups = grouped(rows, days ? dayOf : null, sent)

  return (
    <div className="days">
      {groups.map((group, index) => (
        <section key={group.key}>
          {group.title && <h2 className="day">{group.title}</h2>}
          <div className="entries">
            {lined(
              group.rows,
              bundled && !pick && !(more && index === groups.length - 1),
            ).map((line) =>
              'rows' in line ? (
                <EmailBundle key={line.key} line={line} />
              ) : (
                <Entry key={line.key} row={line.row} pick={pick} />
              ),
            )}
          </div>
        </section>
      ))}
    </div>
  )
})

function Entry({ row, pick }: { row: Row; pick?: Pick }) {
  const entry = (
    <Link
      to={hrefFor(row)}
      className="entry"
      data-picked={pick?.chosen.has(row.id) || undefined}
    >
      {row.email ? (
        <>
          <Initials email={row.email} size={48} />
          <EmailCopy row={row} email={row.email} />
          <EmailSide row={row} email={row.email} />
        </>
      ) : (
        <>
          <Thumb url={row.thumbnailUrl} looked={row} size={52} />
          <div className="entry-copy">
            <div className="entry-title">{named(row)}</div>
            <Within row={row} />
            <Gist row={row} className="entry-summary" />
          </div>
          <Side row={row} />
        </>
      )}
    </Link>
  )

  if (!pick) return entry

  return (
    <div className="entry-pick">
      <Checkbox
        color="brand"
        checked={pick.chosen.has(row.id)}
        disabled={!pick.pickable(row)}
        onChange={() => pick.toggle(row.id)}
        aria-label={`Select ${named(row)}`}
      />
      {entry}
    </div>
  )
}
