import { screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, test } from 'vitest'
import { Asks } from '../../app/javascript/components/Asks'
import { fakeClient, show } from './support/screen'

const ask = (id: string, key: string, summary: string | null = null) => ({
  id,
  type: 'note',
  key,
  title: null,
  mime: null,
  summary,
  thumbnailUrl: null,
  staged: false,
  analyzedAt: null,
  unsummarized: null,
  createdAt: new Date().toISOString(),
  parent: null,
})

describe('Asks', () => {
  test('lists past asks, each opening its note', async () => {
    const { client, asked } = fakeClient({
      Asks: () => ({
        feeds: {
          hasMore: false,
          nextCursor: null,
          nodes: [
            ask('2', 'Which films did I watch in May?', 'Three films.'),
            ask('1', 'Claude session'),
          ],
        },
      }),
    })
    show(<Asks />, client)

    const newest = await screen.findByRole('link', {
      name: /Which films did I watch in May\?/,
    })
    expect(newest.getAttribute('href')).toBe('/items/2')
    expect(screen.getByText('Three films.')).toBeTruthy()
    expect(
      screen.getByRole('link', { name: /Claude session/ }).getAttribute('href'),
    ).toBe('/items/1')
    expect(
      screen.getByRole('link', { name: 'Ask xixo' }).getAttribute('href'),
    ).toBe('/ask')
    expect(asked.find((one) => one.name === 'Asks')?.variables.after).toBeNull()
  })

  test('shows older asks on request', async () => {
    const { client, asked } = fakeClient({
      Asks: ({ after }) => ({
        feeds: after
          ? { hasMore: false, nextCursor: null, nodes: [ask('1', 'First')] }
          : { hasMore: true, nextCursor: 'c1', nodes: [ask('2', 'Second')] },
      }),
    })
    show(<Asks />, client)

    await userEvent.click(
      await screen.findByRole('button', { name: 'Show older asks' }),
    )

    await screen.findByRole('link', { name: /First/ })
    expect(screen.getByRole('link', { name: /Second/ })).toBeTruthy()
    await waitFor(() =>
      expect(asked.some((one) => one.variables.after === 'c1')).toBe(true),
    )
  })

  test('says what the page is for when nothing was asked', async () => {
    const { client } = fakeClient({
      Asks: () => ({ feeds: { hasMore: false, nextCursor: null, nodes: [] } }),
    })
    show(<Asks />, client)

    expect(await screen.findByText('No asks yet')).toBeTruthy()
  })
})
