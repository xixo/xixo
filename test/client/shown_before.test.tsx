import { renderHook } from '@testing-library/react'
import { beforeEach, expect, test } from 'vitest'
import { useShownBefore } from '../../app/javascript/hooks/useShownBefore'

beforeEach(() => window.localStorage.clear())

test('shows what it showed last time until the new list arrives', () => {
  const first = renderHook(
    ({ shown }: { shown: string[] | null }) => useShownBefore('tiles', shown),
    { initialProps: { shown: null as string[] | null } },
  )
  expect(first.result.current).toEqual([])

  first.rerender({ shown: ['videos', 'email'] })
  expect(first.result.current).toEqual(['videos', 'email'])

  const second = renderHook(() => useShownBefore('tiles', null))
  expect(second.result.current).toEqual(['videos', 'email'])
})

test('forgets a tile that is gone and survives a broken saved value', () => {
  window.localStorage.setItem('tiles', '{broken')
  expect(
    renderHook(() => useShownBefore('tiles', null)).result.current,
  ).toEqual([])

  renderHook(() => useShownBefore('tiles', []))
  expect(window.localStorage.getItem('tiles')).toBe('[]')
})
