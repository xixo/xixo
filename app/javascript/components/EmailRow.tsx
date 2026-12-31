import { IconMessages, IconPaperclip } from '@tabler/icons-react'
import { Link } from 'react-router-dom'
import type { RowFragment } from 'xixo'
import { toned } from '../looks'
import { dated } from '../when'

type Email = NonNullable<RowFragment['email']>

const SHADES = [
  '#007aff',
  '#5856d6',
  '#af52de',
  '#ff2d55',
  '#ff3b30',
  '#ff9500',
  '#a2845e',
  '#34c759',
  '#30b0c7',
  '#32ade6',
]
const WORD = (1n << 64n) - 1n

export function shadeOf(seed: string) {
  let sum = 5381n
  for (const letter of seed.toLowerCase()) {
    sum = (sum * 33n + BigInt(letter.codePointAt(0) ?? 0)) & WORD
  }

  return Number(sum % BigInt(SHADES.length))
}

export function initialsOf(email: Email) {
  return lettersOf(email.sender ?? email.senderAddress ?? '')
}

export function lettersOf(name: string) {
  const words = name
    .replace(/@.*/, '')
    .split(/[\s._-]+/)
    .filter((word) => /\p{L}|\p{N}/u.test(word))
  const letters = (words.length > 1 ? [words[0], words.at(-1)] : words)
    .map(
      (word = '') => Array.from(word.replace(/[^\p{L}\p{N}]/gu, ''))[0] ?? '',
    )
    .join('')

  return letters.toUpperCase() || '?'
}

export function senderOf(email: Email) {
  return email.sender ?? email.senderAddress ?? 'Unknown sender'
}

export function gistOf(row: RowFragment, email: Email) {
  return row.summary ?? email.opening
}

export function Monogram({
  letters,
  seed,
  size,
}: {
  letters: string
  seed: string
  size: number
}) {
  return (
    <span
      className="initials"
      style={{
        ...toned(SHADES[shadeOf(seed)]),
        width: size,
        height: size,
        fontSize: Math.round(size * 0.38),
      }}
      aria-hidden
    >
      {letters}
    </span>
  )
}

export function Initials({ email, size }: { email: Email; size: number }) {
  return (
    <Monogram
      letters={initialsOf(email)}
      seed={email.senderAddress ?? email.sender ?? ''}
      size={size}
    />
  )
}

export function SenderLine({ email }: { email: Email }) {
  const words = (
    <>
      <Initials email={email} size={44} />
      <span className="song-names">
        <span className="song-title">{senderOf(email)}</span>
        {email.senderAddress && email.senderAddress !== senderOf(email) && (
          <span className="song-by">{email.senderAddress}</span>
        )}
      </span>
    </>
  )

  return email.senderAddress ? (
    <Link
      to={`/email/${encodeURIComponent(email.senderAddress.toLowerCase())}`}
      className="artist sender-line"
    >
      {words}
    </Link>
  ) : (
    <div className="artist sender-line">{words}</div>
  )
}

function EmailCounts({ email }: { email: Email }) {
  return (
    <>
      {email.attachments > 0 && (
        <span
          className="email-count"
          title={`${email.attachments} ${email.attachments === 1 ? 'attachment' : 'attachments'}`}
        >
          <IconPaperclip size={13} aria-hidden />
          {email.attachments}
        </span>
      )}
      {email.messages > 1 && (
        <span
          className="email-count"
          title={`${email.messages} messages in the thread`}
        >
          <IconMessages size={13} aria-hidden />
          {email.messages}
        </span>
      )}
    </>
  )
}

function EmailWhen({ row, email }: { row: RowFragment; email: Email }) {
  const at = email.sentAt ?? row.createdAt

  return (
    <time className="entry-when" dateTime={at}>
      {dated(at)}
    </time>
  )
}

export function EmailSide({ row, email }: { row: RowFragment; email: Email }) {
  return (
    <span className="entry-side email-side">
      <EmailCounts email={email} />
      <EmailWhen row={row} email={email} />
    </span>
  )
}

export function EmailCopy({ row, email }: { row: RowFragment; email: Email }) {
  const gist = gistOf(row, email)

  return (
    <div className="entry-copy">
      <div className="entry-title email-sender">{senderOf(email)}</div>
      <div className="email-subject">{email.subject ?? 'No subject'}</div>
      {gist && <div className="entry-summary email-gist">{gist}</div>}
    </div>
  )
}

export function EmailPoster({
  row,
  email,
}: {
  row: RowFragment
  email: Email
}) {
  const gist = gistOf(row, email)

  return (
    <span className="tile-poster email-poster">
      <span className="email-from">
        <Initials email={email} size={32} />
        <span className="tile-title email-sender">{senderOf(email)}</span>
        <span className="entry-side email-side">
          <EmailCounts email={email} />
          <EmailWhen row={row} email={email} />
        </span>
      </span>
      <span className="email-subject">{email.subject ?? 'No subject'}</span>
      {gist && <span className="tile-summary email-gist">{gist}</span>}
    </span>
  )
}

export type MailLine<T extends RowFragment> =
  | { key: string; row: T }
  | { key: string; address: string; name: string; rows: T[] }

export function digestOf<T extends RowFragment>(rows: readonly T[]) {
  const personal: MailLine<T>[] = []
  const bundles = new Map<string, T[]>()

  for (const row of rows) {
    const address = row.email?.senderAddress?.toLowerCase()

    if (row.email?.bulk && address) {
      bundles.set(address, [...(bundles.get(address) ?? []), row])
    } else {
      personal.push({ key: row.id, row })
    }
  }

  return [
    ...personal,
    ...[...bundles].map(
      ([address, held]): MailLine<T> =>
        held.length === 1
          ? { key: held[0].id, row: held[0] }
          : {
              key: `bundle ${address} ${held[0].id}`,
              address,
              name: held[0].email ? senderOf(held[0].email) : address,
              rows: held,
            },
    ),
  ]
}

export function EmailBundle({
  address,
  name,
  rows,
}: {
  address: string
  name: string
  rows: RowFragment[]
}) {
  const subjects = rows.map((row) => row.email?.subject ?? 'No subject')

  return (
    <Link
      to={`/email/${encodeURIComponent(address)}`}
      className="entry"
      aria-label={`${rows.length} messages from ${name}`}
    >
      <Monogram letters={lettersOf(name)} seed={address} size={48} />
      <div className="entry-copy">
        <div className="entry-title email-sender">{name}</div>
        <div className="email-subject">{subjects[0]}</div>
        <div className="entry-summary email-gist">
          {subjects.slice(1).join(' · ')}
        </div>
      </div>
      <span className="entry-side email-side">
        <span className="email-bundled">{rows.length}</span>
      </span>
    </Link>
  )
}
