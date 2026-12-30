import { useEffect, useState } from 'react'

function before(name: string): string[] {
  try {
    const held = JSON.parse(window.localStorage.getItem(name) ?? '[]')

    return Array.isArray(held)
      ? held.filter((key) => typeof key === 'string')
      : []
  } catch {
    return []
  }
}

export function useShownBefore(name: string, shown: string[] | null): string[] {
  const [kept] = useState(() => before(name))
  const listed = shown?.join('\n')

  useEffect(() => {
    if (listed === undefined) return

    window.localStorage.setItem(
      name,
      JSON.stringify(listed === '' ? [] : listed.split('\n')),
    )
  }, [name, listed])

  return shown ?? kept
}
