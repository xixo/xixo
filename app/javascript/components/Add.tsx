import { Alert, Button, Textarea, TextInput } from '@mantine/core'
import {
  IconArrowLeft,
  IconChevronRight,
  IconFile,
  IconFolder,
  IconLink,
  IconListCheck,
  IconNotes,
  IconPhoto,
  IconSparkles,
} from '@tabler/icons-react'
import {
  type ChangeEvent,
  createContext,
  type ReactNode,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { AddNoteDocument, FetchUrlDocument, SnapshotUrlDocument } from 'xixo'
import { useMutation } from 'xixo/react'
import { asUrl, type Intent, intentFor, shortly } from '../add'
import { useSay } from './Say'
import { useUploads } from './Uploads'

export interface Added {
  key: string
  label: string
  detail: string
  to: string
}

export type Outcome =
  | { ok: true; added: Added }
  | { ok: false; refused: string }

type Step = 'pick' | 'note' | 'link'

interface Adding {
  opened: boolean
  step: Step
  setStep: (step: Step) => void
  text: string
  setText: (text: string) => void
  added: Added[]
  addedAt: number | null
  busy: boolean
  open: (seed?: string) => void
  close: () => void
  keepUrl: (url: string, intent: Intent) => Promise<Outcome>
  keepNote: (title: string, body: string) => Promise<Outcome>
}

const Context = createContext<Adding | null>(null)

export function useAdd() {
  const held = useContext(Context)

  if (!held) throw new Error('useAdd needs an AddProvider above it')

  return held
}

function typing(target: EventTarget | null) {
  if (!(target instanceof HTMLElement)) return false

  return (
    target.isContentEditable ||
    target instanceof HTMLInputElement ||
    target instanceof HTMLTextAreaElement
  )
}

export function AddProvider({ children }: { children: ReactNode }) {
  const uploads = useUploads()

  const [opened, setOpened] = useState(false)
  const [text, setText] = useState('')
  const [step, setStep] = useState<Step>('pick')
  const [added, setAdded] = useState<Added[]>([])
  const [addedAt, setAddedAt] = useState<number | null>(null)

  const note = useMutation(AddNoteDocument)
  const snapshot = useMutation(SnapshotUrlDocument)
  const fetched = useMutation(FetchUrlDocument)

  const busy = note.loading || snapshot.loading || fetched.loading

  const remember = useCallback((entry: Added) => {
    setAdded((held) => [entry, ...held].slice(0, 6))
    setAddedAt(Date.now())
  }, [])

  const keepUrl = useCallback(
    async (given: string, wanted: Intent): Promise<Outcome> => {
      const parsed = asUrl(given)

      if (!parsed) return { ok: false, refused: 'That is not a web address.' }

      const address = parsed.toString()
      const where = shortly(parsed)

      if (wanted === 'snapshot') {
        const { data: answered, error } = await snapshot.attempt({
          url: address,
        })
        const run = answered?.snapshotUrl?.run

        if (!run)
          return {
            ok: false,
            refused: error?.message ?? 'That page could not be taken.',
          }

        const entry = {
          key: run.id,
          label: where,
          detail: 'being rendered',
          to: '/',
        }

        remember(entry)

        return { ok: true, added: entry }
      }

      const { data: answered, error } = await fetched.attempt({
        url: address,
      })
      const run = answered?.fetchUrl?.run

      if (!run)
        return {
          ok: false,
          refused: error?.message ?? 'That file could not be fetched.',
        }

      const entry = {
        key: run.id,
        label: where,
        detail: 'being fetched',
        to: '/',
      }

      remember(entry)

      return { ok: true, added: entry }
    },
    [snapshot, fetched, remember],
  )

  const keepNote = useCallback(
    async (given: string, written: string): Promise<Outcome> => {
      if (!written.trim())
        return { ok: false, refused: 'A note needs something in it.' }

      const { data: answered, error } = await note.attempt({
        title: given.trim() || null,
        body: written,
      })
      const item = answered?.addNote?.feed

      if (!item)
        return {
          ok: false,
          refused: error?.message ?? 'That note could not be kept.',
        }

      const entry = {
        key: item.id,
        label: item.title ?? 'Note',
        detail: 'kept',
        to: `/items/${item.id}`,
      }

      remember(entry)

      return { ok: true, added: entry }
    },
    [note, remember],
  )

  const open = useCallback((seed?: string) => {
    if (seed !== undefined) setText(seed)
    setStep(seed === undefined ? 'pick' : asUrl(seed) ? 'link' : 'note')
    setOpened(true)
  }, [])

  // Whatever is on the clipboard decides what it becomes: files go the way a
  // drop goes, and anything with text in it opens the box already filled.
  useEffect(() => {
    const pasted = (event: ClipboardEvent) => {
      if (typing(event.target)) return

      const data = event.clipboardData

      if (!data) return

      if (data.files.length > 0) {
        event.preventDefault()
        uploads.add(data.files)
        return
      }

      const written = data.getData('text/plain')

      if (!written.trim()) return

      event.preventDefault()
      open(written)
    }

    window.addEventListener('paste', pasted)

    return () => window.removeEventListener('paste', pasted)
  }, [uploads.add, open])

  const value = useMemo<Adding>(
    () => ({
      opened,
      step,
      setStep,
      text,
      setText,
      added,
      addedAt,
      busy,
      open,
      close: () => setOpened(false),
      keepUrl,
      keepNote,
    }),
    [opened, step, text, added, addedAt, busy, open, keepUrl, keepNote],
  )

  return <Context.Provider value={value}>{children}</Context.Provider>
}

const HINTS = {
  note: 'Its first line names it.',
  link: 'xixo keeps the page as it looks now, or the file at that address.',
}

export function AddPanel() {
  const { step, setStep, text, setText, close, busy, keepUrl, keepNote } =
    useAdd()
  const { add } = useUploads()
  const say = useSay()
  const navigate = useNavigate()
  const photos = useRef<HTMLInputElement>(null)
  const loose = useRef<HTMLInputElement>(null)
  const folder = useRef<HTMLInputElement>(null)
  const [refused, setRefused] = useState<string | null>(null)

  const chosen = (event: ChangeEvent<HTMLInputElement>) => {
    if (event.currentTarget.files?.length) {
      add(event.currentTarget.files)
      close()
    }
    event.currentTarget.value = ''
  }

  const write = (next: 'note' | 'link') => {
    setRefused(null)
    if (next === 'link' && !asUrl(text)) setText('')
    setStep(next)
  }

  const keep = async () => {
    setRefused(null)

    const found = asUrl(text)
    const outcome =
      step === 'link'
        ? await keepUrl(text, found ? intentFor(found) : 'snapshot')
        : await keepNote('', text)

    if (!outcome.ok) {
      setRefused(outcome.refused)
      return
    }

    setText('')
    close()
    say({ text: `${outcome.added.label} is ${outcome.added.detail}.` })
  }

  if (step !== 'pick') {
    const title = step === 'note' ? 'Add a note' : 'Keep a link'
    const field = {
      autoFocus: true,
      'aria-label': step === 'note' ? 'Note' : 'Link',
      'data-autofocus': true,
      value: text,
      disabled: busy,
      placeholder: step === 'note' ? 'Write a note' : 'https://',
      onChange: (
        event: ChangeEvent<HTMLInputElement> | ChangeEvent<HTMLTextAreaElement>,
      ) => {
        setText(event.currentTarget.value)
        setRefused(null)
      },
    }

    return (
      <form
        className="add-write"
        aria-label={title}
        onSubmit={(event) => {
          event.preventDefault()
          if (text.trim() && !busy) keep()
        }}
      >
        <header className="filter-head">
          <button
            type="button"
            className="bar-key"
            aria-label="Back"
            onClick={() => setStep('pick')}
          >
            <IconArrowLeft size={20} />
          </button>
          <h2>{title}</h2>
          <Button
            type="submit"
            size="xs"
            color="brand"
            loading={busy}
            disabled={!text.trim()}
          >
            Keep
          </Button>
        </header>
        {step === 'note' ? (
          <Textarea
            {...field}
            rows={7}
            onKeyDown={(event) => {
              if (event.key === 'Enter' && (event.metaKey || event.ctrlKey))
                event.currentTarget.form?.requestSubmit()
            }}
          />
        ) : (
          <TextInput {...field} inputMode="url" />
        )}
        <p className="inset-note">{HINTS[step]}</p>
        {refused && <Alert color="red">{refused}</Alert>}
      </form>
    )
  }

  const rows: {
    name: string
    Icon: typeof IconSparkles
    act: () => void
    see?: { to: string; name: string }
  }[] = [
    {
      name: 'Ask xixo',
      Icon: IconSparkles,
      act: () => {
        close()
        window.setTimeout(
          () => document.querySelector<HTMLElement>('.hunt input')?.focus(),
          50,
        )
      },
    },
    {
      name: 'Add a todo',
      Icon: IconListCheck,
      act: () => {
        close()
        navigate('/todos', { state: { adding: Date.now() } })
      },
      see: { to: '/todos', name: 'To do' },
    },
    {
      name: 'Choose photos',
      Icon: IconPhoto,
      act: () => photos.current?.click(),
      see: { to: '/?kind=image', name: 'Photos' },
    },
    {
      name: 'Choose files',
      Icon: IconFile,
      act: () => loose.current?.click(),
      see: { to: '/?type=file', name: 'Files' },
    },
    {
      name: 'Choose a folder',
      Icon: IconFolder,
      act: () => folder.current?.click(),
    },
    {
      name: 'Add a note',
      Icon: IconNotes,
      act: () => write('note'),
      see: { to: '/?type=note', name: 'Notes' },
    },
    {
      name: 'Keep a link',
      Icon: IconLink,
      act: () => write('link'),
      see: { to: '/?type=address', name: 'Links' },
    },
  ]

  return (
    <section className="front" aria-label="Add">
      {rows.map(({ name, Icon, act, see }) => (
        <div key={name} className="add-row">
          <button type="button" className="front-row" onClick={act}>
            <Icon size={24} />
            <span>{name}</span>
          </button>
          {see && (
            <Link
              to={see.to}
              className="add-see"
              aria-label={`Open ${see.name}`}
              onClick={close}
            >
              {see.name}
              <IconChevronRight size={16} />
            </Link>
          )}
        </div>
      ))}

      <input
        ref={photos}
        type="file"
        accept="image/*,video/*"
        multiple
        hidden
        onChange={chosen}
      />
      <input ref={loose} type="file" multiple hidden onChange={chosen} />
      <input
        ref={folder}
        type="file"
        multiple
        hidden
        onChange={chosen}
        {...({ webkitdirectory: '' } as Record<string, string>)}
      />
    </section>
  )
}
