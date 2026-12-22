import {
  IconAlignLeft,
  IconBraces,
  IconCalendar,
  IconFile,
  IconFileDescription,
  IconFileText,
  IconLink,
  IconMail,
  IconMicrophone,
  IconNotes,
  IconPhoto,
  IconTable,
  IconTag,
  IconTicket,
  IconUserCircle,
  IconVideo,
  IconWaveform,
  IconWorld,
} from '@tabler/icons-react'
import type { CSSProperties } from 'react'

export const TYPE = {
  file: 'xixo:file',
  note: 'xixo:note',
  address: 'xixo:address',
  tag: 'xixo:tag',
  mime: 'xixo:mime',
} as const

export type Short = keyof typeof TYPE

export const SHORTS = Object.keys(TYPE) as Short[]

export const KEPT: string[] = [TYPE.file, TYPE.note]
export const LINKED: string[] = [TYPE.file, TYPE.note, TYPE.address]

const PLURAL: Record<Short, string> = {
  file: 'files',
  note: 'notes',
  address: 'links',
  tag: 'tags',
  mime: 'content types',
}

export const FAMILIES = [
  'pdf',
  'email',
  'xlsx',
  'contact',
  'data',
  'calendar',
  'text',
  'doc',
  'audio',
  'video',
  'image',
  'page',
  'pkpass',
  'file',
] as const

export type Family = (typeof FAMILIES)[number]

const GLYPHS: Record<string, typeof IconFile> = {
  pdf: IconFileText,
  image: IconPhoto,
  text: IconAlignLeft,
  data: IconBraces,
  email: IconMail,
  xlsx: IconTable,
  doc: IconFileDescription,
  audio: IconWaveform,
  video: IconVideo,
  calendar: IconCalendar,
  contact: IconUserCircle,
  page: IconWorld,
  pkpass: IconTicket,
  file: IconFile,
  [TYPE.note]: IconNotes,
  [TYPE.address]: IconLink,
  [TYPE.tag]: IconTag,
  [TYPE.mime]: IconBraces,
}

const TONES: Record<string, string> = {
  [TYPE.note]: 'var(--k-note)',
  [TYPE.address]: 'var(--k-address)',
  [TYPE.tag]: 'var(--k-tag)',
  [TYPE.mime]: 'var(--muted)',
}

const LABELS: Record<string, string> = {
  [TYPE.note]: 'Note',
  [TYPE.address]: 'Link',
  [TYPE.tag]: 'Tag',
  [TYPE.mime]: 'Content type',
  pdf: 'PDF',
  image: 'Photo',
  text: 'Text',
  data: 'Data',
  email: 'Email',
  xlsx: 'Spreadsheet',
  doc: 'Document',
  audio: 'Audio',
  video: 'Video',
  calendar: 'Calendar',
  contact: 'Contact',
  page: 'Page',
  pkpass: 'Pass',
  file: 'File',
}

const SHEETS = new Set([
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'application/vnd.ms-excel',
  'application/vnd.oasis.opendocument.spreadsheet',
])

const DOCS = new Set([
  'application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.oasis.opendocument.text',
])

const DATA = new Set([
  'application/json',
  'application/xml',
  'text/csv',
  'text/tab-separated-values',
])

export function familyOf(mime?: string | null): Family {
  const held = (mime ?? '').toLowerCase()

  if (held === 'application/pdf') return 'pdf'
  if (held === 'message/rfc822') return 'email'
  if (held === 'text/calendar') return 'calendar'
  if (held === 'text/vcard') return 'contact'
  if (held === 'application/vnd.apple.pkpass') return 'pkpass'
  if (held === 'xixo/page' || held === 'xixo/entry') return 'page'
  if (SHEETS.has(held)) return 'xlsx'
  if (DOCS.has(held)) return 'doc'
  if (DATA.has(held)) return 'data'
  if (held.startsWith('image/')) return 'image'
  if (held.startsWith('video/')) return 'video'
  if (held.startsWith('audio/')) return 'audio'
  if (held.startsWith('text/')) return 'text'

  return 'file'
}

export interface Looked {
  type: string
  mime?: string | null
  episode?: { id: string } | null
}

export interface Look {
  tone: string
  glyph: typeof IconFile
  label: string
}

export function lookOf({ type: given, mime, episode }: Looked): Look {
  const type =
    given === TYPE.file && mime === 'text/markdown' ? TYPE.note : given

  if (episode) {
    return { tone: toneOf('audio'), glyph: IconMicrophone, label: 'Podcast' }
  }

  if (type !== TYPE.file && TONES[type]) {
    return { tone: TONES[type], glyph: GLYPHS[type], label: LABELS[type] }
  }

  const family = familyOf(mime)

  return { tone: toneOf(family), glyph: GLYPHS[family], label: LABELS[family] }
}

export function toneOf(family: string): string {
  return (FAMILIES as readonly string[]).includes(family)
    ? `var(--k-${family})`
    : 'var(--k-file)'
}

export function glyphOf(kind: string): typeof IconFile {
  return GLYPHS[kind] ?? IconFile
}

export function toned(tone: string): CSSProperties {
  return { '--tone': tone } as CSSProperties
}

export function shortOf(type: string | null | undefined): Short | null {
  const found = Object.entries(TYPE).find(([, full]) => full === type)

  return found ? (found[0] as Short) : null
}

export function pluralOf(type: string): string {
  const short = shortOf(type)

  return short ? PLURAL[short] : type
}

export function headingOf(type: string): string {
  const name = pluralOf(type)

  return name.charAt(0).toUpperCase() + name.slice(1)
}

export function typeFrom(given: string | null): string | null {
  return given && given in TYPE ? TYPE[given as Short] : null
}

export function hrefFor(feed: {
  id: string
  type: string
  key?: string | null
  episode?: { id: string; podcast: { id: string } } | null
}) {
  if (feed.type === TYPE.address && feed.key)
    return `/${feed.key.replace(/^\//, '')}`

  if (feed.episode)
    return `/podcasts/${feed.episode.podcast.id}/${feed.episode.id}`

  return `/items/${feed.id}`
}
