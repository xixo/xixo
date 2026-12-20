import {
  Button,
  CopyButton,
  Loader,
  NativeSelect,
  SegmentedControl,
} from '@mantine/core'
import { IconArrowRight, IconPlugOff, IconSparkles } from '@tabler/icons-react'
import {
  lazy,
  type ReactNode,
  Suspense,
  useEffect,
  useRef,
  useState,
} from 'react'
import { useLocation, useNavigate, useSearchParams } from 'react-router-dom'
import {
  AskCatalogDocument,
  AskMachinesDocument,
  MachineChangedDocument,
} from 'xixo'
import { useQuery, useSubscription } from 'xixo/react'
import { useTitle } from '../hooks/useTitle'
import { Failed } from './Failed'
import { Nothing, Page, PickLine, Section } from './Grouped'
import { useAloud } from './Say'

const AskTerminal = lazy(() => import('./AskTerminal'))

const LOCAL = 'local'

const KEPT_AS = 'xixo.ask.with'

export const PROGRAMS: Record<string, { name: string; maker: string }> = {
  claude: { name: 'Claude', maker: 'Anthropic' },
  codex: { name: 'ChatGPT', maker: 'OpenAI' },
}

interface AskMachine {
  id: string
  name: string
  programs: string[]
  on: boolean
  connected: boolean
  turnOn: string
  devFolders: string[]
  turnOnDev: string
}

export interface Asked {
  question?: string
  session?: string
  machineId?: string
  folder?: string | null
}

export function useAskMachines() {
  const { data, loading, error, refetch } = useQuery(AskMachinesDocument)
  const { data: changed } = useSubscription(MachineChangedDocument, {})

  useEffect(() => {
    if (changed) refetch()
  }, [changed, refetch])

  const machines = (data?.askMachines ?? []) as AskMachine[]
  const offered = Object.keys(PROGRAMS).filter((program) =>
    machines.some((machine) => machine.programs.includes(program)),
  )

  return { machines, offered, data, loading, error, refetch }
}

function chosenFrom(params: URLSearchParams, offered: string[]) {
  const wanted = params.get('with') ?? localStorage.getItem(KEPT_AS) ?? LOCAL

  return { wanted, chosen: offered.includes(wanted) ? wanted : LOCAL }
}

export function AskWith() {
  const [params, setParams] = useSearchParams()
  const { offered } = useAskMachines()
  const { chosen } = chosenFrom(params, offered)

  return (
    <div className="ask-with">
      {offered.length > 0 && (
        <SegmentedControl
          aria-label="Ask with"
          radius="xl"
          value={chosen}
          onChange={(next) => {
            localStorage.setItem(KEPT_AS, next)
            setParams({ with: next }, { replace: true })
          }}
          data={[
            { value: LOCAL, label: 'Local' },
            ...offered.map((program) => ({
              value: program,
              label: PROGRAMS[program].name,
            })),
          ]}
        />
      )}
    </div>
  )
}

export function Ask() {
  useTitle('Ask')
  const [params] = useSearchParams()
  const location = useLocation()
  const navigate = useNavigate()
  const [asked, setAsked] = useState(() => (location.state ?? {}) as Asked)
  const { machines, offered, data, loading, error, refetch } = useAskMachines()

  useEffect(() => {
    if (location.state)
      navigate(location.pathname + location.search, {
        replace: true,
        state: null,
      })
  }, [location, navigate])

  const { wanted, chosen } = chosenFrom(params, offered)

  return (
    <div className="ask-page" data-wide={chosen !== LOCAL}>
      <Page title="Ask">
        {error && <Failed error={error} retry={refetch} />}
        {loading && !data ? (
          <Loader size="sm" color="var(--accent)" />
        ) : chosen === LOCAL ? (
          <Local />
        ) : (
          <Hosted
            key={chosen}
            program={chosen}
            asked={chosen === wanted ? asked : {}}
            onAsked={() => setAsked({})}
            administrator={Boolean(data?.administrator)}
            machines={machines.filter((held) => held.programs.includes(chosen))}
          />
        )}
      </Page>
    </div>
  )
}

function Local() {
  const [question, setQuestion] = useState('')
  const navigate = useNavigate()
  const field = useRef<HTMLInputElement>(null)
  const ask = useAloud(AskCatalogDocument, 'That could not be asked.')

  useEffect(() => field.current?.focus(), [])

  const submit = async () => {
    if (!question.trim()) return

    const answered = await ask.execute({ question: question.trim() })
    const held = answered?.askCatalog
    if (held) navigate(`/items/${held.feed.id}`)
  }

  return (
    <section className="ask">
      <form
        className="ask-bar"
        onSubmit={(event) => {
          event.preventDefault()
          if (!ask.loading) submit()
        }}
      >
        <IconSparkles size={17} color="var(--accent)" />
        <input
          ref={field}
          value={question}
          onChange={(event) => setQuestion(event.currentTarget.value)}
          placeholder="Ask a question"
          aria-label="Question"
          maxLength={500}
        />
        <Button
          type="submit"
          color="brand"
          size="compact-md"
          loading={ask.loading}
          disabled={!question.trim()}
          rightSection={<IconArrowRight size={15} />}
        >
          Ask
        </Button>
      </form>
      <p className="inset-note">
        Your own model answers from what you keep and the web. The answer is
        kept as a note you can go on asking in.
      </p>
    </section>
  )
}

function Hosted({
  program,
  asked,
  onAsked,
  administrator,
  machines,
}: {
  program: string
  asked: Asked
  onAsked: () => void
  administrator: boolean
  machines: AskMachine[]
}) {
  const ready = machines.find((held) => held.on && held.connected)
  const [picked, setPicked] = useState<string | null>(asked.machineId ?? null)
  const machine =
    machines.find((held) => held.id === picked) ?? ready ?? machines[0]
  const [dev, setDev] = useState(Boolean(asked.folder))
  const [inside, setInside] = useState(asked.folder ?? null)
  const { name, maker } = PROGRAMS[program]
  const folders = machine.devFolders
  const folder = dev
    ? (folders.find((held) => held === inside) ?? folders[0])
    : undefined

  return (
    <>
      {administrator && machine.connected && machine.on && (
        <div className="ask-mode">
          <SegmentedControl
            aria-label="Mode"
            size="xs"
            value={dev ? 'dev' : 'ask'}
            onChange={(next) => setDev(next === 'dev')}
            data={[
              { value: 'ask', label: 'Ask only' },
              { value: 'dev', label: 'Dev' },
            ]}
          />
          {dev && folders.length > 1 && (
            <NativeSelect
              aria-label="Folder"
              size="xs"
              value={folder}
              onChange={(event) => setInside(event.currentTarget.value)}
              data={folders}
            />
          )}
        </div>
      )}
      {machines.length > 1 && (
        <Section label="Machine">
          <PickLine
            name="Machine"
            value={machine.id}
            options={machines.map((held) => ({
              value: held.id,
              label: held.name,
            }))}
            onPick={setPicked}
          />
        </Section>
      )}
      {!machine.connected ? (
        <Nothing icon={IconPlugOff} title={`${machine.name} is offline`}>
          {name} opens here when it connects again.
        </Nothing>
      ) : !machine.on ? (
        <TurnOn
          title={`Turn on asking on ${machine.name}`}
          command={machine.turnOn}
          note={`Only you can open it. It uses the account signed in on ${machine.name}, and what you ask, and what it reads from xixo, goes to ${maker}.`}
        >
          {name} is installed on {machine.name}. Run this command in a terminal
          there to use it from this page. {name} opens here right after.
        </TurnOn>
      ) : dev && !folder ? (
        <TurnOn
          title={`Turn on dev mode on ${machine.name}`}
          command={machine.turnOnDev}
          note={`Only you can open it, signed in as an administrator. A sandbox keeps it out of your other files on ${machine.name}. Turn it off there with ask dev off.`}
        >
          In dev mode {name} can run commands and change files in a project
          folder, such as a checkout of xixo. Run this command in a terminal on{' '}
          {machine.name}, with that folder where it says FOLDER.
        </TurnOn>
      ) : (
        <>
          <Suspense fallback={<Loader size="sm" color="var(--accent)" />}>
            <AskTerminal
              key={`${machine.id}:${folder ?? ''}`}
              machineId={machine.id}
              program={program}
              name={name}
              question={asked.question}
              session={asked.session}
              folder={folder}
              onAsked={onAsked}
            />
          </Suspense>
          <p className="inset-note">
            {name} runs on {machine.name}
            {folder ? '.' : ' with the account signed in there.'}{' '}
            {folder
              ? `It can run commands and change files in ${folder}, and cannot open your other files. It has its own sign-in, which you do here the first time.`
              : 'It cannot run commands or open your files.'}{' '}
            What you ask, and what it reads from xixo, goes to {maker}.{' '}
            {program === 'claude' &&
              'Each answer is kept as a note only you can read. To let it read your catalog, type /mcp, choose xixo, and sign in.'}
          </p>
        </>
      )}
    </>
  )
}

function TurnOn({
  title,
  command,
  note,
  children,
}: {
  title: string
  command: string
  note: string
  children: ReactNode
}) {
  return (
    <section className="ask-turn-on">
      <h2>{title}</h2>
      <p>{children}</p>
      <div className="ask-command">
        <code>{command}</code>
        <CopyButton value={command}>
          {({ copied, copy }) => (
            <Button size="xs" color="brand" onClick={copy}>
              {copied ? 'Copied' : 'Copy command'}
            </Button>
          )}
        </CopyButton>
      </div>
      <p className="inset-note">{note}</p>
    </section>
  )
}
