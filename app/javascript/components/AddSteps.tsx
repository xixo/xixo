import { Alert, Button, Loader, Select, TextInput } from '@mantine/core'
import { IconCheck, IconChevronRight } from '@tabler/icons-react'
import { useState } from 'react'
import {
  AttachResourceDocument,
  DiscoveredDocument,
  UpdateResourceDocument,
} from 'xixo'
import { useMutation, useQuery } from 'xixo/react'
import { unraised } from '../shared'
import {
  Asked,
  type Attaching,
  asked,
  DIRECT,
  glyphFor,
  named,
  seeded,
  type Typed,
} from './attaching'

const FOLDER = 'filesystem'
const NAME = ' name'
const MACHINE = ' machine'
const WHO = ' who'

export function AddSteps({
  type,
  transports,
  administrator,
  initialVia,
  initialKey,
  initialSettings,
  onAttached,
  onClose,
}: {
  type: Attaching
  transports: string[]
  administrator: boolean
  initialVia?: string | null
  initialKey?: string
  initialSettings?: Typed
  onAttached: () => void
  onClose: () => void
}) {
  const attach = useMutation(AttachResourceDocument)
  const update = useMutation(UpdateResourceDocument)
  const onMachine = type.type === FOLDER
  const [typed, setTyped] = useState<Typed>(() => ({
    ...seeded(type),
    ...initialSettings,
  }))
  const [key, setKey] = useState(initialKey ?? '')
  const [name, setName] = useState('')
  const [personal, setPersonal] = useState(!administrator || type.delegated)
  const [via, setVia] = useState(
    initialVia ?? (onMachine ? transports[0] : null) ?? DIRECT,
  )
  const [at, setAt] = useState(0)
  const [refused, setRefused] = useState<string | null>(null)
  const [made, setMade] = useState<{ id: string; told: string | null } | null>(
    null,
  )

  const fields = type.fields.filter((field) => asked(field, typed))
  const questions = fields.filter((field) => field.asked)
  const extras = fields.filter((field) => !field.asked)
  const routed = type.routable && transports.length > 0
  const offering = onMachine && via !== DIRECT
  const discovery = useQuery(
    DiscoveredDocument,
    { via, type: type.type },
    { skip: !offering },
  )
  const folders = (discovery.data?.discovered ?? []).flatMap((node) =>
    node.services.flatMap((service) =>
      service.address ? [service.address] : [],
    ),
  )

  const steps = [
    ...(type.keyed && !made ? [NAME] : []),
    ...(onMachine && routed && transports.length > 1 ? [MACHINE] : []),
    ...questions.map((field) => field.name),
    WHO,
  ]
  const step = steps[Math.min(at, steps.length - 1)]
  const last = step === WHO
  const question = questions.find((field) => field.name === step)
  const answer = question ? `${typed[question.name] ?? ''}`.trim() : key.trim()
  const needed = step === NAME || question?.required === true
  const busy = attach.loading || update.loading
  const Glyph = glyphFor(type.type)

  const put = (field: string, value: string | boolean) =>
    setTyped((held) => ({ ...held, [field]: value }))

  async function add() {
    setRefused(null)

    const settings = Object.fromEntries(
      fields.map((field) => [field.name, typed[field.name]]),
    )
    const through = routed && via !== DIRECT ? via : null

    if (made) {
      const { data, error } = await update.attempt({
        id: made.id,
        name: name.trim() || null,
        settings,
        via: routed ? (through ?? '') : null,
      })
      if (!data?.updateResource?.resource)
        return setRefused(error?.message ?? 'That could not be saved.')

      onAttached()
      if (!data.updateResource.checkError) return onClose()
      return setMade({
        id: made.id,
        told: unraised(data.updateResource.checkError),
      })
    }

    const { data, error } = await attach.attempt({
      type: type.type,
      key: key.trim() || null,
      name: name.trim() || null,
      personal,
      settings,
      via: through,
    })
    const answered = data?.attachResource

    if (!answered?.resource)
      return setRefused(error?.message ?? 'That could not be added.')
    if (answered.connectUrl) return window.location.assign(answered.connectUrl)

    onAttached()
    if (!answered.checkError) return onClose()
    setMade({
      id: answered.resource.id,
      told: unraised(answered.checkError),
    })
  }

  const next = () => {
    if (needed && !answer) return
    if (last) add()
    else setAt(steps.indexOf(step) + 1)
  }

  return (
    <form
      className="add-steps"
      onSubmit={(event) => {
        event.preventDefault()
        next()
      }}
    >
      <div className="attach-head">
        <span className="attach-icon attach-icon-large">
          <Glyph size={28} />
        </span>
        <div>
          <h2 className="attach-title">{type.label}</h2>
          <p className="add-blurb">{type.blurb}</p>
        </div>
      </div>

      {steps.length > 1 && (
        <div
          className="add-progress"
          role="progressbar"
          aria-label={`Step ${steps.indexOf(step) + 1} of ${steps.length}`}
          aria-valuemin={1}
          aria-valuemax={steps.length}
          aria-valuenow={steps.indexOf(step) + 1}
        >
          {steps.map((held, index) => (
            <span key={held} data-done={index <= steps.indexOf(step)} />
          ))}
        </div>
      )}

      {made?.told && (
        <Alert color="yellow" title="It is added, but it did not answer">
          {made.told} Check your answers, then try again.
        </Alert>
      )}

      <div key={step} className="add-step">
        {step === NAME && (
          <TextInput
            size="lg"
            label={type.names}
            data-autofocus
            autoFocus
            value={key}
            onChange={(event) => setKey(event.currentTarget.value)}
          />
        )}

        {step === MACHINE && (
          <Pick
            title="Which machine is the folder on?"
            chosen={via}
            options={transports.map((held) => ({
              value: held,
              label: held === 'local' ? 'xixo server' : held,
            }))}
            onPick={(held) => {
              setVia(held)
              if (held !== via) put('folder', '')
            }}
          />
        )}

        {question?.name === 'folder' && offering && discovery.loading ? (
          <Loader size="sm" color="var(--accent)" />
        ) : question?.name === 'folder' && folders.length > 0 ? (
          <Pick
            title="Which folder?"
            chosen={`${typed.folder ?? ''}`}
            options={folders.map((held) => ({
              value: held,
              label: held.split('/').filter(Boolean).pop() ?? held,
              says: held,
            }))}
            onPick={(held) => put('folder', held)}
          />
        ) : question?.kind === 'choice' ? (
          <Pick
            title={question.label}
            says={question.help}
            chosen={`${typed[question.name] ?? ''}`}
            options={(question.options ?? []).map((option) => ({
              value: option.value,
              label: option.label,
            }))}
            onPick={(held) => put(question.name, held)}
          />
        ) : (
          question && (
            <Asked
              large
              field={question}
              kept={false}
              value={typed[question.name]}
              onChange={(held) => put(question.name, held)}
            />
          )
        )}

        {last && !made && administrator && (
          <Pick
            title="Who can use it?"
            chosen={personal ? 'me' : 'everyone'}
            options={[
              {
                value: 'everyone',
                label: 'Everyone here',
                says: 'Anyone signed in here can use it, and so can agents.',
              },
              {
                value: 'me',
                label: 'Only me',
                says: 'Nobody else sees it or what it adds.',
              },
            ]}
            onPick={(held) => setPersonal(held === 'me')}
          />
        )}

        {last && !made && !administrator && (
          <p className="add-blurb">
            Only you will see it. An administrator adds what everyone shares.
          </p>
        )}

        {last && (
          <details className="add-more">
            <summary>
              <IconChevronRight size={16} />
              Advanced
            </summary>
            <div>
              <TextInput
                size="md"
                label="Name"
                description="What lists call it. Leave it empty and xixo names it."
                value={name}
                onChange={(event) => setName(event.currentTarget.value)}
              />
              {!type.keyed && !made && (
                <TextInput
                  size="md"
                  label="Key"
                  description="What tools and addresses call it. Leave it empty and xixo picks one. It cannot be changed later."
                  value={key}
                  onChange={(event) => setKey(event.currentTarget.value)}
                />
              )}
              {routed && !onMachine && (
                <Reached
                  type={type}
                  via={via}
                  transports={transports}
                  onVia={setVia}
                  onAddress={(address) =>
                    type.addressedBy && put(type.addressedBy, address)
                  }
                />
              )}
              {extras.map((field) => (
                <Asked
                  key={field.name}
                  field={field}
                  kept={false}
                  value={typed[field.name]}
                  onChange={(held) => put(field.name, held)}
                />
              ))}
            </div>
          </details>
        )}
      </div>

      {refused && <Alert color="red">{refused}</Alert>}

      <div className="add-acts">
        {steps.indexOf(step) > 0 && (
          <Button
            size="md"
            variant="default"
            disabled={busy}
            onClick={() => setAt(steps.indexOf(step) - 1)}
          >
            Back
          </Button>
        )}
        <Button
          type="submit"
          size="md"
          color="brand"
          loading={busy}
          disabled={needed && !answer}
        >
          {last
            ? made
              ? 'Try again'
              : type.delegated || typed.auth === 'masks'
                ? 'Add and connect'
                : 'Add it'
            : needed || answer || step === MACHINE
              ? 'Continue'
              : 'Skip'}
        </Button>
      </div>
    </form>
  )
}

function Pick({
  title,
  says,
  chosen,
  options,
  onPick,
}: {
  title: string
  says?: string | null
  chosen: string
  options: { value: string; label: string; says?: string }[]
  onPick: (value: string) => void
}) {
  return (
    <fieldset className="add-pick">
      <legend>{title}</legend>
      {says && <p className="add-blurb">{says}</p>}
      {options.map((option) => {
        const on = option.value === chosen

        return (
          <button
            key={option.value}
            type="button"
            aria-pressed={on}
            onClick={() => onPick(option.value)}
          >
            <span>
              {option.label}
              {option.says && <small>{option.says}</small>}
            </span>
            {on && <IconCheck size={18} stroke={2.6} />}
          </button>
        )
      })}
    </fieldset>
  )
}

export function Reached({
  type,
  via,
  transports,
  onVia,
  onAddress,
}: {
  type: Attaching
  via: string
  transports: string[]
  onVia: (via: string) => void
  onAddress?: (address: string) => void
}) {
  const [found, setFound] = useState<string | null>(null)
  const offering = Boolean(onAddress && type.addressedBy && via !== DIRECT)
  const discovery = useQuery(
    DiscoveredDocument,
    { via, type: type.type },
    { skip: !offering },
  )
  const nodes = offering ? (discovery.data?.discovered ?? []) : []

  return (
    <>
      <Select
        size="md"
        label="Reached through"
        description="Pick a machine when only that machine can reach it."
        allowDeselect={false}
        value={via}
        onChange={(next) => {
          onVia(next ?? DIRECT)
          setFound(null)
        }}
        data={[
          { value: DIRECT, label: 'Directly' },
          ...transports.map((held) => ({
            value: held,
            label: held === 'local' ? 'xixo server' : held,
          })),
        ]}
      />
      {offering && nodes.length > 0 && (
        <Select
          size="md"
          label={`On ${via}`}
          description="Pick one to fill in its address."
          placeholder="Pick a machine"
          clearable
          value={found}
          onChange={(picked) => {
            const node = picked === null ? undefined : nodes[Number(picked)]
            const address =
              node?.services.find((service) => service.type === type.type)
                ?.address ?? node?.address

            setFound(picked)
            if (address) onAddress?.(address)
          }}
          data={nodes.map((node, index) => ({
            value: `${index}`,
            label: named(node, type.type),
          }))}
        />
      )}
    </>
  )
}
