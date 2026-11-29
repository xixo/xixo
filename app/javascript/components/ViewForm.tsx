import {
  Alert,
  Button,
  Group,
  Modal,
  Stack,
  Text,
  TextInput,
} from '@mantine/core'
import { useEffect, useState } from 'react'
import { SaveViewDocument } from 'xixo'
import { useMutation } from 'xixo/react'
import { pluralOf } from '../looks'
import {
  NO_SLICE,
  type Slice,
  sliceInput,
  sliceWords,
  usePlaceNamer,
} from './Filters'

export interface Selection {
  type: string | null
  term: string
  slice: Slice
}

export interface View {
  type?: string | null
  query?: string | null
  slice?: {
    machineId?: string | null
    resourceId?: string | null
    analysis?: string | null
    kind?: string | null
    within?: string | null
  } | null
}

export function selectionOf(view: View | null | undefined): Selection {
  return {
    type: view?.type ?? null,
    term: view?.query ?? '',
    slice: {
      machineId: view?.slice?.machineId ?? null,
      resourceId: view?.slice?.resourceId ?? null,
      analysis: view?.slice?.analysis ?? null,
      kind: view?.slice?.kind ?? null,
      within: view?.slice?.within ?? null,
    },
  }
}

export function selectionSet(selection: Selection) {
  return (
    selection.type !== null ||
    selection.term.trim().length > 0 ||
    sliceInput(selection.slice) !== null
  )
}

export function viewInput(selection: Selection) {
  return {
    viewType: selection.type,
    viewQuery: selection.term.trim() || null,
    ...selection.slice,
  }
}

export function selectionWords(
  selection: Selection,
  named: (id: string) => string | null,
) {
  const words = sliceWords(selection.slice, named)

  if (selection.type && !selection.slice.kind)
    words.unshift(pluralOf(selection.type))
  if (selection.term.trim()) words.push(`matching "${selection.term.trim()}"`)

  return words
}

function slugOf(words: string[]) {
  return words
    .join(' ')
    .toLowerCase()
    .replace(/"/g, '')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 63)
    .replace(/-+$/g, '')
}

interface Props {
  opened: boolean
  onClose: () => void
  feed?: { id: string; key: string; title?: string | null } | null
  selection: Selection
  onSaved: (key: string) => void
}

export function ViewForm({ opened, onClose, feed, selection, onSaved }: Props) {
  const save = useMutation(SaveViewDocument)
  const named = usePlaceNamer(!opened)
  const words = selectionWords(selection, named)
  const suggested = slugOf(words)

  const [slug, setSlug] = useState('')
  const [name, setName] = useState('')
  const [refused, setRefused] = useState<string | null>(null)

  useEffect(() => {
    if (!opened) return

    setSlug(feed?.key.replace(/^\//, '') ?? suggested)
    setName(feed?.title ?? '')
    setRefused(null)
  }, [opened, feed, suggested])

  const keep = async () => {
    const { data: answered, error } = await save.attempt({
      id: feed?.id ?? null,
      key: slug,
      title: name.trim() || null,
      ...viewInput(selection),
    })

    if (!answered?.saveFeed?.feed) {
      setRefused(error?.message ?? 'That view could not be saved.')
      return
    }

    onClose()
    onSaved(answered.saveFeed.feed.key)
  }

  return (
    <Modal
      opened={opened}
      onClose={onClose}
      title={feed ? `Edit ${feed.key}` : 'Save this view'}
    >
      <Stack gap="var(--s4)">
        <Text size="sm" c="dimmed">
          {words.length > 0
            ? `A view of ${words.join(', ')}. It keeps these filters, and the list updates as the catalog changes.`
            : 'A view of every file and note. It updates as the catalog changes.'}
        </Text>

        <TextInput
          label="Address"
          description="It becomes a path. Letters, numbers and dashes."
          placeholder="images-on-media"
          value={slug}
          onChange={(event) => setSlug(event.currentTarget.value)}
        />

        <TextInput
          label="Name"
          description="What to call it in a list. Left empty, its address does."
          placeholder="Images on Media"
          value={name}
          onChange={(event) => setName(event.currentTarget.value)}
        />

        {refused && <Alert color="red">{refused}</Alert>}

        <Group justify="flex-end">
          <Button variant="default" onClick={onClose}>
            Cancel
          </Button>
          <Button loading={save.loading} disabled={!slug} onClick={keep}>
            {feed ? 'Save' : 'Save view'}
          </Button>
        </Group>
      </Stack>
    </Modal>
  )
}

export const NO_SELECTION: Selection = { type: null, term: '', slice: NO_SLICE }
