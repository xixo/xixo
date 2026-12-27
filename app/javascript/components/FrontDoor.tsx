import {
  createContext,
  type ReactNode,
  useContext,
  useEffect,
  useMemo,
  useState,
} from 'react'

interface Door {
  open: boolean
  setOpen: (open: boolean) => void
  filtersOn: number | null
  setFiltersOn: (on: number | null) => void
  slot: HTMLElement | null
  setSlot: (slot: HTMLElement | null) => void
}

const FrontDoor = createContext<Door>({
  open: false,
  setOpen: () => {},
  filtersOn: null,
  setFiltersOn: () => {},
  slot: null,
  setSlot: () => {},
})

export function FrontDoorProvider({ children }: { children: ReactNode }) {
  const [open, setOpen] = useState(false)
  const [filtersOn, setFiltersOn] = useState<number | null>(null)
  const [slot, setSlot] = useState<HTMLElement | null>(null)
  const door = useMemo(
    () => ({ open, setOpen, filtersOn, setFiltersOn, slot, setSlot }),
    [open, filtersOn, slot],
  )

  return <FrontDoor.Provider value={door}>{children}</FrontDoor.Provider>
}

export const useFrontDoor = () => useContext(FrontDoor)

export function useFilterPage(on: number) {
  const { slot, setOpen, setFiltersOn } = useFrontDoor()

  useEffect(() => setFiltersOn(on), [on, setFiltersOn])
  useEffect(
    () => () => {
      setFiltersOn(null)
      setOpen(false)
    },
    [setFiltersOn, setOpen],
  )

  return { slot, close: () => setOpen(false) }
}
