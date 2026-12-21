import { Checkbox, Select, Textarea, TextInput } from '@mantine/core'
import {
  IconAddressBook,
  IconBrandGit,
  IconBrandGithub,
  IconBrandGoogleDrive,
  IconBrandNotion,
  IconBrandOnedrive,
  IconBrandSlack,
  IconBucket,
  IconCalendar,
  IconCloud,
  IconCpu,
  IconDatabase,
  IconDeviceDesktop,
  IconFolders,
  IconGitBranch,
  IconMail,
  IconMapPin,
  IconMessageQuestion,
  IconMovie,
  IconMusic,
  IconPlug,
  IconPuzzle,
  IconRss,
  IconSearch,
  IconServer2,
  IconWorld,
  IconWorldDownload,
} from '@tabler/icons-react'
import type { DiscoveredQuery, ResourceTypesQuery } from 'xixo'

export type Attaching = ResourceTypesQuery['resourceTypes'][number]

export type Field = Attaching['fields'][number]

export type Typed = Record<string, string | boolean>

type Node = DiscoveredQuery['discovered'][number]

export interface Editing {
  id: string
  type: string
  key: string
  name?: string | null
  settings: Record<string, unknown>
  heldCredentials: string[]
  via?: string | null
}

export const DIRECT = ' directly'

type Glyph = typeof IconPuzzle

const GLYPHS: Record<string, Glyph> = {
  database: IconDatabase,
  s3: IconBucket,
  webdav: IconServer2,
  filesystem: IconFolders,
  'oauth-google': IconBrandGoogleDrive,
  'microsoft-graph': IconBrandOnedrive,
  search: IconSearch,
  weather: IconCloud,
  places: IconMapPin,
  curl: IconWorldDownload,
  musicbrainz: IconMusic,
  'video-details': IconMovie,
  feedback: IconMessageQuestion,
  web: IconWorld,
  rss: IconRss,
  imap: IconMail,
  caldav: IconCalendar,
  carddav: IconAddressBook,
  'openai-compatible': IconCpu,
  mcp: IconPlug,
  github: IconBrandGithub,
  notion: IconBrandNotion,
  slack: IconBrandSlack,
  git: IconGitBranch,
  repository: IconBrandGit,
  machine: IconDeviceDesktop,
}

export const GROUPS: {
  title: string
  short: string
  tone: string
  types: string[]
}[] = [
  {
    title: 'Where your files live',
    short: 'Files',
    tone: 'var(--k-text)',
    types: ['s3', 'webdav', 'filesystem', 'oauth-google', 'microsoft-graph'],
  },
  {
    title: 'The web',
    short: 'Web',
    tone: 'var(--k-data)',
    types: [
      'search',
      'curl',
      'web',
      'rss',
      'weather',
      'places',
      'musicbrainz',
      'video-details',
    ],
  },
  {
    title: 'Mail, calendars and contacts',
    short: 'Mail',
    tone: 'var(--k-email)',
    types: ['imap', 'caldav', 'carddav'],
  },
  {
    title: 'Models and tools',
    short: 'Models',
    tone: 'var(--k-image)',
    types: ['openai-compatible', 'mcp', 'feedback'],
  },
  {
    title: 'Where you work',
    short: 'Work',
    tone: 'var(--k-page)',
    types: ['github', 'notion', 'slack', 'git', 'repository'],
  },
]

export function glyphFor(type: string): Glyph {
  return GLYPHS[type] ?? IconPuzzle
}

export function named(node: Node, type: string) {
  const services = node.services
    .filter((service) => service.type === type)
    .map((service) => service.name)

  return [
    node.hostName ?? node.addresses[0] ?? 'a machine',
    node.addresses[0],
    node.online ? null : 'offline',
    ...services,
  ]
    .filter(Boolean)
    .join(' · ')
}

export function asked(field: Field, typed: Typed) {
  return (field.shownWhen ?? []).every((condition) =>
    condition.values.includes(`${typed[condition.field] ?? ''}`),
  )
}

export function seeded(type: Attaching, editing?: Editing): Typed {
  return Object.fromEntries(
    type.fields.map((field) => {
      const held = editing?.settings[field.name]

      if (editing?.heldCredentials.includes(field.name)) return [field.name, '']
      if (Array.isArray(held)) return [field.name, held.join('\n')]
      if (held !== undefined && held !== null)
        return [field.name, typeof held === 'boolean' ? held : `${held}`]

      return [
        field.name,
        field.kind === 'boolean' ? field.value === 'true' : (field.value ?? ''),
      ]
    }),
  )
}

export function Asked({
  large = false,
  field,
  kept,
  value,
  onChange,
}: {
  large?: boolean
  field: Field
  kept: boolean
  value: string | boolean | undefined
  onChange: (next: string | boolean) => void
}) {
  if (field.kind === 'choice') {
    return (
      <Select
        size={large ? 'lg' : 'md'}
        label={field.label}
        autoFocus={large}
        description={field.help}
        allowDeselect={false}
        withAsterisk={field.required}
        value={typeof value === 'string' ? value : null}
        onChange={(next) => next !== null && onChange(next)}
        data={(field.options ?? []).map((option) => ({
          value: option.value,
          label: option.label,
        }))}
      />
    )
  }

  if (
    field.kind === 'list' ||
    field.kind === 'lines' ||
    field.kind === 'text'
  ) {
    return (
      <Textarea
        size={large ? 'lg' : 'md'}
        label={field.label}
        autoFocus={large}
        description={
          kept
            ? [field.help, 'Something is held. Left empty, it stays as it is.']
                .filter(Boolean)
                .join(' ')
            : field.help
        }
        placeholder={kept ? '••••••••' : (field.placeholder ?? undefined)}
        withAsterisk={field.required && !kept}
        autosize
        minRows={3}
        maxRows={12}
        spellCheck={false}
        autoComplete="off"
        value={typeof value === 'string' ? value : ''}
        onChange={(event) => onChange(event.currentTarget.value)}
      />
    )
  }

  if (field.kind === 'boolean') {
    return (
      <Checkbox
        size={large ? 'lg' : 'md'}
        label={field.label}
        autoFocus={large}
        description={field.help}
        checked={value === true}
        onChange={(event) => onChange(event.currentTarget.checked)}
      />
    )
  }

  return (
    <TextInput
      size={large ? 'lg' : 'md'}
      label={field.label}
      autoFocus={large}
      description={
        kept
          ? [field.help, 'Something is held. Left empty, it stays as it is.']
              .filter(Boolean)
              .join(' ')
          : field.help
      }
      placeholder={
        kept
          ? field.secret
            ? '••••••••'
            : 'as it is'
          : (field.placeholder ?? undefined)
      }
      type={field.secret ? 'password' : 'text'}
      autoComplete={field.secret ? 'new-password' : 'off'}
      inputMode={field.kind === 'integer' ? 'numeric' : undefined}
      withAsterisk={field.required && !kept}
      value={typeof value === 'string' ? value : ''}
      onChange={(event) => onChange(event.currentTarget.value)}
    />
  )
}
