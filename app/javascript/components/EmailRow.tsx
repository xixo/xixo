import { IconMessages, IconPaperclip } from '@tabler/icons-react'
import type { RowFragment } from 'xixo'
import { lookOf, toned } from '../looks'
import { dated } from '../when'

type Email = NonNullable<RowFragment['email']>

export function initialsOf(email: Email) {
  const name = email.sender ?? email.senderAddress ?? ''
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

export function Initials({
  row,
  email,
  size,
}: {
  row: RowFragment
  email: Email
  size: number
}) {
  return (
    <span
      className="thumb-blank initials"
      style={{
        ...toned(lookOf(row).tone),
        width: size,
        height: size,
        fontSize: Math.round(size * 0.36),
      }}
      aria-hidden
    >
      {initialsOf(email)}
    </span>
  )
}

export function EmailSide({ row, email }: { row: RowFragment; email: Email }) {
  const at = email.sentAt ?? row.createdAt

  return (
    <span className="entry-side email-side">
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
      <time className="entry-when" dateTime={at}>
        {dated(at)}
      </time>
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
    <span className="tile-poster email-poster" style={toned(lookOf(row).tone)}>
      <span className="email-from">
        <Initials row={row} email={email} size={28} />
        <span className="tile-title email-sender">{senderOf(email)}</span>
      </span>
      <span className="email-subject">{email.subject ?? 'No subject'}</span>
      {gist && <span className="tile-summary email-gist">{gist}</span>}
      <span className="tile-foot">
        <EmailSide row={row} email={email} />
      </span>
    </span>
  )
}
