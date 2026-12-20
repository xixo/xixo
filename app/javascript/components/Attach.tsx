import { Alert, Button, Loader, Modal, Stack, TextInput } from '@mantine/core'
import {
  IconArrowLeft,
  IconCheck,
  IconChevronRight,
  IconSearch,
} from '@tabler/icons-react'
import { type CSSProperties, useState } from 'react'
import { ResourceTypesDocument, UpdateResourceDocument } from 'xixo'
import { useMutation, useQuery } from 'xixo/react'
import { unraised } from '../shared'
import { AddSteps, Reached } from './AddSteps'
import {
  Asked,
  type Attaching,
  asked,
  DIRECT,
  type Editing,
  type Field,
  GROUPS,
  glyphFor,
  seeded,
  type Typed,
} from './attaching'
import { LinkMark } from './Mark'

const LINKED = 'machine'

function gist(blurb: string) {
  const first = blurb.split(/(?<=\.)\s/)[0] ?? blurb

  return first.length > 110 ? `${first.slice(0, 107)}…` : first
}

function grouped(types: readonly Attaching[]) {
  const placed = new Set(GROUPS.flatMap((group) => group.types))
  const sections = GROUPS.map((group) => ({
    title: group.title,
    short: group.short,
    tone: group.tone,
    types: group.types.flatMap((name) =>
      types.filter((held) => held.type === name),
    ),
  }))
  const rest = types.filter((held) => !placed.has(held.type))

  return [
    ...sections,
    {
      title: 'Everything else',
      short: 'Other',
      tone: 'var(--k-file)',
      types: rest,
    },
  ].filter((section) => section.types.length > 0)
}

export function Attach({
  opened,
  onClose,
  onAttached,
  editing,
  transports = [],
  administrator = false,
  initialType,
  initialVia,
  initialKey,
  initialSettings,
  held = [],
  onLinkUp,
}: {
  opened: boolean
  onClose: () => void
  onAttached: () => void
  editing?: Editing
  transports?: string[]
  administrator?: boolean
  initialType?: string
  initialVia?: string | null
  initialKey?: string
  initialSettings?: Typed
  held?: { type: string; key: string; name?: string | null }[]
  onLinkUp?: () => void
}) {
  const { data, loading } = useQuery(ResourceTypesDocument, {})
  const [chosen, setChosen] = useState<string | null>(
    editing?.type ?? initialType ?? null,
  )
  const [find, setFind] = useState('')
  const [shelf, setShelf] = useState<string | null>(null)

  const all = data?.resourceTypes ?? []
  const types = all.filter((one) => one.type !== LINKED)
  const type = all.find(
    (one) =>
      one.type === chosen && (one.type !== LINKED || one.type === initialType),
  )
  const needle = find.trim().toLowerCase()
  const everything = grouped(types)
  const sections = grouped(
    needle
      ? types.filter((one) =>
          `${one.label} ${one.type} ${one.blurb}`
            .toLowerCase()
            .includes(needle),
        )
      : types,
  ).filter((section) => shelf === null || section.short === shelf)

  return (
    <Modal
      opened={opened}
      onClose={onClose}
      title={
        editing ? (
          `Change ${editing.key}`
        ) : type ? (
          <Button
            variant="subtle"
            color="gray"
            size="compact-sm"
            leftSection={<IconArrowLeft size={15} />}
            onClick={() => setChosen(null)}
          >
            All resources
          </Button>
        ) : (
          'Add a resource'
        )
      }
      withCloseButton
      size={type ? 'lg' : 'xl'}
      padding="var(--s5)"
    >
      {loading && !data ? (
        <Loader size="sm" color="var(--accent)" />
      ) : !type ? (
        <div className="attach-picker">
          <div className="attach-intro">
            <TextInput
              size="md"
              radius="xl"
              autoFocus
              leftSection={<IconSearch size={16} />}
              placeholder="Find a kind of resource"
              aria-label="Find a kind of resource"
              value={find}
              onChange={(event) => setFind(event.currentTarget.value)}
            />

            <div className="shelf">
              <button
                type="button"
                className="chip"
                data-on={shelf === null}
                aria-pressed={shelf === null}
                onClick={() => setShelf(null)}
              >
                All
              </button>
              {everything.map((section) => (
                <button
                  key={section.short}
                  type="button"
                  className="chip"
                  data-on={shelf === section.short}
                  aria-pressed={shelf === section.short}
                  style={{ '--tone': section.tone } as CSSProperties}
                  onClick={() =>
                    setShelf(shelf === section.short ? null : section.short)
                  }
                >
                  <span className="attach-dot" />
                  {section.short}
                </button>
              ))}
            </div>
          </div>

          {onLinkUp && !needle && shelf === null && (
            <button type="button" className="attach-machine" onClick={onLinkUp}>
              <span className="attach-icon">
                <LinkMark size={20} />
              </span>
              <span>
                <span className="attach-name">Link up a machine</span>
                <span className="attach-gist">
                  Share folders and models from a Mac or a Linux computer.
                </span>
              </span>
              <IconChevronRight size={18} />
            </button>
          )}

          {sections.map((section) => (
            <section
              key={section.title}
              className="attach-group"
              style={{ '--tone': section.tone } as CSSProperties}
            >
              <h3 className="attach-group-title">{section.title}</h3>
              <div className="attach-grid">
                {section.types.map((kind) => {
                  const Icon = glyphFor(kind.type)
                  const added = held.filter((one) => one.type === kind.type)
                  const settled =
                    added.length > 0 && kind.fields.length === 0 && !kind.keyed

                  return (
                    <button
                      key={kind.type}
                      type="button"
                      className="attach-card"
                      title={
                        added.length > 0
                          ? `Added: ${added.map((one) => one.name || one.key).join(', ')}`
                          : kind.blurb
                      }
                      disabled={settled}
                      onClick={() => setChosen(kind.type)}
                    >
                      <span className="attach-card-top">
                        <span className="attach-icon">
                          <Icon size={20} />
                        </span>
                        {added.length > 0 && (
                          <span className="attach-meta">
                            <IconCheck size={12} stroke={3} />
                            {added.length === 1
                              ? 'Added'
                              : `${added.length} added`}
                          </span>
                        )}
                      </span>
                      <span className="attach-name">{kind.label}</span>
                      <span className="attach-gist">{gist(kind.blurb)}</span>
                    </button>
                  )
                })}
              </div>
            </section>
          ))}

          {sections.length === 0 && (
            <div className="attach-none">
              Nothing matches {find.trim() || 'that'}.
            </div>
          )}
        </div>
      ) : editing ? (
        <Change
          type={type}
          editing={editing}
          transports={transports}
          onSaved={onAttached}
          onClose={onClose}
        />
      ) : (
        <AddSteps
          key={type.type}
          type={type}
          transports={transports}
          administrator={administrator}
          initialVia={initialVia}
          initialKey={initialKey}
          initialSettings={initialSettings}
          onAttached={onAttached}
          onClose={onClose}
        />
      )}
    </Modal>
  )
}

function Change({
  type,
  editing,
  transports,
  onSaved,
  onClose,
}: {
  type: Attaching
  editing: Editing
  transports: string[]
  onSaved: () => void
  onClose: () => void
}) {
  const update = useMutation(UpdateResourceDocument)
  const [name, setName] = useState(editing.name ?? '')
  const [typed, setTyped] = useState<Typed>(() => seeded(type, editing))
  const [via, setVia] = useState(editing.via ?? DIRECT)
  const [refused, setRefused] = useState<string | null>(null)
  const [warned, setWarned] = useState<string | null>(null)

  const Glyph = glyphFor(type.type)
  const kept = (field: Field) => editing.heldCredentials.includes(field.name)
  const shown = type.fields.filter((field) => asked(field, typed))
  const missing = shown.filter(
    (field) =>
      field.required && !kept(field) && !`${typed[field.name] ?? ''}`.trim(),
  )
  const routed = type.routable && transports.length > 0

  async function save() {
    setRefused(null)
    setWarned(null)

    const { data, error } = await update.attempt({
      id: editing.id,
      name: name.trim() || null,
      settings: Object.fromEntries(
        shown.map((field) => [field.name, typed[field.name]]),
      ),
      via: routed ? (via === DIRECT ? '' : via) : null,
    })

    if (!data?.updateResource?.resource)
      return setRefused(error?.message ?? 'That could not be saved.')

    onSaved()
    if (!data.updateResource.checkError) return onClose()
    setWarned(unraised(data.updateResource.checkError))
  }

  return (
    <Stack gap="var(--s5)">
      <div className="attach-head">
        <span className="attach-icon attach-icon-large">
          <Glyph size={28} />
        </span>
        <div>
          <h2 className="attach-title">{type.label}</h2>
          <p className="add-blurb">{type.blurb}</p>
        </div>
      </div>

      <TextInput
        size="md"
        label="Name"
        description="What lists call it."
        placeholder={editing.key}
        value={name}
        onChange={(event) => setName(event.currentTarget.value)}
      />
      {shown.map((field) => (
        <Asked
          key={field.name}
          field={field}
          kept={kept(field)}
          value={typed[field.name]}
          onChange={(next) =>
            setTyped((held) => ({ ...held, [field.name]: next }))
          }
        />
      ))}
      {routed && (
        <Reached type={type} via={via} transports={transports} onVia={setVia} />
      )}

      {refused && <Alert color="red">{refused}</Alert>}
      {warned && (
        <Alert color="yellow" title="Saved, but it did not answer">
          {warned}
        </Alert>
      )}

      <div className="add-acts">
        <Button size="md" variant="default" onClick={onClose}>
          {warned ? 'Done' : 'Cancel'}
        </Button>
        <Button
          size="md"
          color="brand"
          onClick={save}
          loading={update.loading}
          disabled={missing.length > 0}
        >
          Save it
        </Button>
      </div>
    </Stack>
  )
}
