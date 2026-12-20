import { type ReactNode, useLayoutEffect, useState } from 'react'
import { createPortal } from 'react-dom'

export const BAR_FILTERS = 'bar-filters'

export function InBar({ children }: { children: ReactNode }) {
  const [slot, setSlot] = useState<Element | null>(null)

  useLayoutEffect(() => setSlot(document.getElementById(BAR_FILTERS)), [])

  return slot ? createPortal(children, slot) : children
}
