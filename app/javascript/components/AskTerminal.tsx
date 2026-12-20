import { Button } from '@mantine/core'
import { FitAddon } from '@xterm/addon-fit'
import { WebLinksAddon } from '@xterm/addon-web-links'
import { Terminal } from '@xterm/xterm'
import '@xterm/xterm/css/xterm.css'
import { useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { OpenAskDocument } from 'xixo'
import { useMutation } from 'xixo/react'
import { AskLine, type LineState } from '../askLine'

const SAYS: Record<Exclude<LineState, 'open'>, string> = {
  opening: 'Opening…',
  away: 'The connection dropped. Connecting again…',
  moved: 'This session is open in another window now.',
  ended: 'This session ended.',
  refused: 'This could not be opened.',
}

const ACTS: Partial<Record<LineState, string>> = {
  moved: 'Use it here',
  ended: 'Start again',
  refused: 'Try again',
}

const follow = (_: MouseEvent, uri: string) => {
  if (/^https?:\/\//i.test(uri))
    window.open(uri, '_blank', 'noopener,noreferrer')
}

function colors(dark: boolean) {
  return dark
    ? {
        background: '#1a1a1d',
        foreground: '#f0f0f4',
        cursor: '#a5a6ff',
        selectionBackground: '#4a4be280',
      }
    : {
        background: '#f2f2f7',
        foreground: '#111114',
        cursor: '#4a4be2',
        cursorAccent: '#f2f2f7',
        selectionBackground: '#4a4be240',
      }
}

export default function AskTerminal({
  machineId,
  program,
  name,
  question,
  session,
  folder,
  onAsked,
}: {
  machineId: string
  program: string
  name: string
  question?: string
  session?: string
  folder?: string
  onAsked: () => void
}) {
  const box = useRef<HTMLDivElement>(null)
  const line = useRef<AskLine | null>(null)
  const [state, setState] = useState<LineState>('opening')
  const [why, setWhy] = useState<string>()
  const [kept, setKept] = useState<string>()
  const { attempt } = useMutation(OpenAskDocument)
  const ask = useRef(attempt)
  ask.current = attempt
  const told = useRef(onAsked)
  told.current = onAsked
  const asked = useRef({ question, session })

  useEffect(() => {
    if (!box.current) return

    const dark = window.matchMedia('(prefers-color-scheme: dark)')
    const terminal = new Terminal({
      cursorBlink: true,
      fontFamily: '"IBM Plex Mono", ui-monospace, Menlo, monospace',
      fontSize: 13,
      linkHandler: { activate: follow },
      macOptionIsMeta: true,
      minimumContrastRatio: 4.5,
      scrollback: 5000,
      theme: colors(dark.matches),
    })
    const fit = new FitAddon()
    terminal.loadAddon(fit)
    terminal.loadAddon(new WebLinksAddon(follow))
    terminal.open(box.current)
    fit.fit()

    const held = new AskLine({
      ...asked.current,
      onKept: setKept,
      ticket: async () => {
        const { data, error } = await ask.current({
          machineId,
          program,
          folder,
        })
        if (!data?.openAsk) throw new Error(error?.message ?? SAYS.refused)

        return data.openAsk.ticket
      },
      size: () => ({ cols: terminal.cols, rows: terminal.rows }),
      onStart: () => {
        asked.current = { question: undefined, session: undefined }
        told.current()
        terminal.reset()
      },
      onData: (bytes, shown) => terminal.write(bytes, shown),
      onState: (next, reason) => {
        setState(next)
        setWhy(reason)
        if (next === 'open') terminal.focus()
      },
    })
    line.current = held

    const recolor = () => {
      terminal.options.theme = colors(dark.matches)
    }
    const resized = new ResizeObserver(() => fit.fit())
    const heard = [
      terminal.onData((text) => held.type(text)),
      terminal.onBinary((text) => held.typeBinary(text)),
      terminal.onResize((size) => held.size(size)),
    ]
    dark.addEventListener('change', recolor)
    resized.observe(box.current)
    held.open()

    return () => {
      held.close()
      line.current = null
      dark.removeEventListener('change', recolor)
      resized.disconnect()
      for (const one of heard) one.dispose()
      terminal.dispose()
    }
  }, [machineId, program, folder])

  const act = ACTS[state]

  return (
    <div className="ask-terminal" data-state={state}>
      <section ref={box} className="ask-screen" aria-label={name} />
      {state !== 'open' && (
        <div className="ask-state" role="status">
          <span>{why ?? SAYS[state]}</span>
          {act && (
            <Button
              size="xs"
              color="brand"
              onClick={() => line.current?.open()}
            >
              {act}
            </Button>
          )}
        </div>
      )}
      {kept && (
        <Link className="ask-end ask-kept" to={`/items/${kept}`}>
          Open the note
        </Link>
      )}
      {state === 'open' && (
        <button
          type="button"
          className="ask-end"
          onClick={() => line.current?.finish()}
        >
          End session
        </button>
      )}
    </div>
  )
}
