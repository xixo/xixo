import { Button } from '@mantine/core'
import { IconLink, IconSearch } from '@tabler/icons-react'
import { useCallback, useEffect, useRef, useState } from 'react'
import { useLocation, useNavigate, useSearchParams } from 'react-router-dom'
import { asUrl, type Intent, intentFor, shortly } from '../add'
import { useAdd } from './Add'

const SEARCH_PAUSE = 250

const SCOPES: Record<string, { hint: string; label: string }> = {
  '/podcasts': {
    hint: 'Find a show',
    label: 'Find a show, or paste its link',
  },
  '/videos': {
    hint: 'Find a movie or a show',
    label: 'Find a movie or a show',
  },
  '/music': {
    hint: 'Find a song or an album',
    label: 'Find a song or an album',
  },
}

const EMAIL = { hint: 'Search email', label: 'Search email' }

const OFFERS: { intent: Intent; what: string; where: string }[] = [
  { intent: 'snapshot', what: 'Keep the page', where: 'as it looks now' },
  { intent: 'fetch', what: 'Keep the file', where: 'at that address' },
]

// The same box searches and adds. Anything with a space in it is a search and
// nothing else; the moment what is typed reads as an address, the two ways of
// keeping it are offered under the bar and Enter takes the likelier one.
export function Hunt() {
  const [params, setParams] = useSearchParams()
  const navigate = useNavigate()
  const { keepUrl, busy } = useAdd()
  const term = params.get('q') ?? ''
  const [draft, setDraft] = useState(term)
  const [wanted, setWanted] = useState<Intent | null>(null)
  const [said, setSaid] = useState<string | null>(null)
  const box = useRef<HTMLInputElement | null>(null)
  const sought = useRef(term)
  const { pathname } = useLocation()
  const scope =
    SCOPES[pathname] ??
    (pathname === '/' && params.get('kind') === 'email' ? EMAIL : undefined)

  useEffect(() => {
    if (term === sought.current) return

    sought.current = term
    setDraft(term)
  }, [term])

  useEffect(() => {
    const reach = (event: KeyboardEvent) => {
      if (event.key !== '/' || event.metaKey || event.ctrlKey || event.altKey) {
        return
      }

      const on = event.target as HTMLElement | null

      if (on?.isContentEditable) return
      if (on && /^(INPUT|TEXTAREA|SELECT)$/.test(on.tagName)) return

      event.preventDefault()
      box.current?.focus()
      box.current?.select()
    }

    window.addEventListener('keydown', reach)

    return () => window.removeEventListener('keydown', reach)
  }, [])

  const found = scope ? null : asUrl(draft)
  const intent = wanted ?? (found ? intentFor(found) : 'snapshot')
  const offering = found !== null && said === null

  const search = useCallback(
    (text: string) => {
      const next = new URLSearchParams(window.location.search)

      if (text) next.set('q', text)
      else next.delete('q')

      sought.current = text

      if (scope || window.location.pathname === '/')
        setParams(next, { replace: true })
      else navigate(`/?${next.toString()}`)
    },
    [setParams, navigate, scope],
  )

  useEffect(() => {
    const text = draft.trim()

    if (found || text === sought.current) return

    const pause = window.setTimeout(() => search(text), SEARCH_PAUSE)

    return () => window.clearTimeout(pause)
  }, [draft, found, search])

  const reachAsk = (tries = 40) => {
    const row = document.querySelector<HTMLElement>('[data-ask-row]')

    if (row) row.focus()
    else if (tries > 0) window.setTimeout(() => reachAsk(tries - 1), 50)
  }

  const keep = async (taking: Intent) => {
    const outcome = await keepUrl(draft, taking)

    setSaid(
      outcome.ok
        ? `${outcome.added.label} — ${outcome.added.detail}`
        : outcome.refused,
    )

    if (outcome.ok) setDraft('')

    window.setTimeout(() => setSaid(null), 4000)
  }

  return (
    <form
      className="hunt"
      onSubmit={(event) => {
        event.preventDefault()

        if (found) keep(intent)
        else search(draft.trim())
      }}
    >
      {found ? (
        <IconLink size={17} color="var(--accent)" />
      ) : (
        <IconSearch size={17} color="var(--muted)" />
      )}

      <input
        ref={box}
        value={draft}
        onChange={(event) => {
          setDraft(event.currentTarget.value)
          setWanted(null)
          setSaid(null)
        }}
        onKeyDown={(event) => {
          if (event.key === 'Escape') {
            setDraft('')
            event.currentTarget.blur()
            return
          }

          const question = draft.trim()
          const onward =
            event.key === 'ArrowDown' ||
            (event.key === 'Tab' && !event.shiftKey)

          if (!scope && !offering && question && onward) {
            event.preventDefault()
            if (question !== sought.current) search(question)
            reachAsk()
            return
          }

          if (!offering) return

          if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
            event.preventDefault()
            setWanted(intent === 'snapshot' ? 'fetch' : 'snapshot')
          }
        }}
        placeholder={scope?.hint ?? 'Search or ask'}
        aria-label={
          scope?.label ?? 'Search everything you own, or paste an address'
        }
      />

      {!draft && <kbd className="hunt-key">/</kbd>}

      {term && !found && (
        <Button
          variant="subtle"
          color="gray"
          size="compact-xs"
          onClick={() => {
            const next = new URLSearchParams(params)
            next.delete('q')
            setDraft('')
            setParams(next)
          }}
        >
          Clear
        </Button>
      )}

      {said && <div className="hunt-drop hunt-said">{said}</div>}

      {offering && (
        <div className="hunt-drop">
          {OFFERS.map((offer) => (
            <button
              key={offer.intent}
              type="button"
              className="hunt-row"
              data-on={intent === offer.intent}
              disabled={busy}
              onMouseDown={(event) => event.preventDefault()}
              onClick={() => keep(offer.intent)}
            >
              <span className="hunt-what">{offer.what}</span>
              <span className="hunt-address">{shortly(found)}</span>
              <span className="hunt-where">{offer.where}</span>
            </button>
          ))}
        </div>
      )}
    </form>
  )
}
