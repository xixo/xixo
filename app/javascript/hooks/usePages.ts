import { useEffect, useRef, useState } from 'react'

interface Paged<T> {
  nodes: readonly T[]
}

export function useCursor(asked: string) {
  const [cursor, setCursor] = useState<string | null>(null)
  const [held, setHeld] = useState(asked)

  if (held !== asked) {
    setHeld(asked)
    setCursor(null)
  }

  return [cursor, setCursor] as const
}

// Asking for the next page sets the cursor, but the answer arrives later and
// the query holds the page before it in the meantime. Reacting to the cursor
// alone would append the page already on screen a second time, so what has
// been taken is remembered and only a page that has not been is added.
export function usePages<T>(
  page: Paged<T> | null | undefined,
  cursor: string | null,
  asked = '',
): [rows: T[], stale: boolean] {
  const [held, setHeld] = useState<{ rows: T[]; asked: string }>({
    rows: [],
    asked,
  })
  const taken = useRef<Paged<T> | null>(null)

  useEffect(() => {
    if (!page || page === taken.current) return

    taken.current = page
    setHeld(({ rows }) => ({
      rows: cursor ? [...rows, ...page.nodes] : [...page.nodes],
      asked,
    }))
  }, [page, cursor, asked])

  return [held.rows, held.asked !== asked]
}
