import { screen } from '@testing-library/react'
import { afterEach, describe, expect, test, vi } from 'vitest'
import { Fallen } from '../../app/javascript/components/Fallen'
import { reporter } from '../../app/javascript/xixo'
import { fakeClient, show } from './support/screen'

const Broken = () => {
  throw new Error('it broke')
}

const page = (
  <Fallen>
    <Broken />
  </Fallen>
)

afterEach(() => vi.restoreAllMocks())

describe('a page that fails', () => {
  test('says the report was sent', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => {})
    vi.spyOn(reporter, 'tell').mockResolvedValue(true)
    show(page, fakeClient({}).client)

    expect(await screen.findByText(/xixo sent a report/)).toBeTruthy()
  })

  test('asks for the message to be shared when it was not', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => {})
    vi.spyOn(reporter, 'tell').mockResolvedValue(false)
    show(page, fakeClient({}).client)

    expect(await screen.findByText(/share the message below/)).toBeTruthy()
    expect(screen.queryByText(/xixo sent a report/)).toBeNull()
  })
})
