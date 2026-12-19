const DAY = 86400

export function ago(at: string) {
  const seconds = Math.round((Date.now() - new Date(at).getTime()) / 1000)

  if (seconds < 60) return 'just now'
  if (seconds < 3600) return `${Math.floor(seconds / 60)}m ago`
  if (seconds < DAY) return `${Math.floor(seconds / 3600)}h ago`

  return `${Math.floor(seconds / DAY)}d ago`
}

export function dated(at: string) {
  const then = new Date(at)
  const seconds = (Date.now() - then.getTime()) / 1000

  if (seconds < 7 * DAY) return ago(at)

  const sameYear = then.getFullYear() === new Date().getFullYear()

  return then.toLocaleDateString(undefined, {
    month: 'short',
    day: sameYear ? 'numeric' : undefined,
    year: sameYear ? undefined : 'numeric',
  })
}

function daysSince(then: Date) {
  const now = new Date()
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate())
  const day = new Date(then.getFullYear(), then.getMonth(), then.getDate())

  return Math.round((today.getTime() - day.getTime()) / (DAY * 1000))
}

export function dayOf(at: string) {
  const then = new Date(at)
  const days = daysSince(then)

  if (days <= 0) return 'Today'
  if (days === 1) return 'Yesterday'
  if (days < 7) return then.toLocaleDateString(undefined, { weekday: 'long' })

  return then.toLocaleDateString(
    undefined,
    then.getFullYear() === new Date().getFullYear()
      ? { weekday: 'short', month: 'short', day: 'numeric' }
      : { month: 'short', day: 'numeric', year: 'numeric' },
  )
}

export function spanOf(at: string) {
  const then = new Date(at)
  const days = daysSince(then)

  if (days <= 0) return 'Today'
  if (days === 1) return 'Yesterday'
  if (days < 7) return 'This week'

  return then.toLocaleDateString(undefined, {
    month: 'long',
    year:
      then.getFullYear() === new Date().getFullYear() ? undefined : 'numeric',
  })
}
