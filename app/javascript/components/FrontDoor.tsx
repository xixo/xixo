import {
  createContext,
  type ReactNode,
  useContext,
  useEffect,
  useMemo,
  useState,
} from 'react'

export type FrontPage = 'places' | 'filters'

interface Door {
  page: FrontPage | null
  setPage: (page: FrontPage | null) => void
  filtersOn: number | null
  setFiltersOn: (on: number | null) => void
  slot: HTMLElement | null
  setSlot: (slot: HTMLElement | null) => void
}

const FrontDoor = createContext<Door>({
  page: null,
  setPage: () => {},
  filtersOn: null,
  setFiltersOn: () => {},
  slot: null,
  setSlot: () => {},
})

export function FrontDoorProvider({ children }: { children: ReactNode }) {
  const [page, setPage] = useState<FrontPage | null>(null)
  const [filtersOn, setFiltersOn] = useState<number | null>(null)
  const [slot, setSlot] = useState<HTMLElement | null>(null)
  const door = useMemo(
    () => ({ page, setPage, filtersOn, setFiltersOn, slot, setSlot }),
    [page, filtersOn, slot],
  )

  return <FrontDoor.Provider value={door}>{children}</FrontDoor.Provider>
}

export const useFrontDoor = () => useContext(FrontDoor)

export function useFilterPage(on: number) {
  const { slot, setPage, setFiltersOn } = useFrontDoor()

  useEffect(() => setFiltersOn(on), [on, setFiltersOn])
  useEffect(
    () => () => {
      setFiltersOn(null)
      setPage(null)
    },
    [setFiltersOn, setPage],
  )

  return { slot, close: () => setPage(null) }
}
