import { screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { expect, test } from 'vitest'
import { listened, Played } from '../../app/javascript/components/Played'
import { fakeClient, show } from './support/screen'

const heard = (plays: number) => ({
  listening: {
    days: 7,
    plays,
    seconds: plays * 200,
    added: 12,
    mostPlayed:
      plays === 0
        ? []
        : [
            {
              plays: 3,
              feed: { id: '5', title: 'So What', key: 'so-what.mp3' },
              episode: null,
            },
            {
              plays: 1,
              feed: null,
              episode: { id: '9', title: 'Episode one' },
            },
          ],
  },
})

test('shows what the person played and clears it when they are sure', async () => {
  let plays = 4
  const { client, asked } = fakeClient({
    Listening: () => heard(plays),
    ClearPlays: () => {
      plays = 0
      return { clearPlays: { cleared: 4 } }
    },
  })
  show(<Played />, client)

  expect(
    await screen.findByText(
      /You played 4 times in the last 7 days, for 13 minutes\./,
    ),
  ).toBeTruthy()
  expect(screen.getByText(/12 files joined the catalog/)).toBeTruthy()
  expect(
    screen.getByRole('link', { name: 'So What' }).getAttribute('href'),
  ).toBe('/items/5')
  expect(screen.getByText('Episode one')).toBeTruthy()
  expect(screen.getByText('3 plays')).toBeTruthy()

  await userEvent.click(screen.getByRole('button', { name: 'Clear history' }))
  expect(asked.some((ask) => ask.name === 'ClearPlays')).toBe(false)
  await userEvent.click(
    screen.getByRole('button', { name: 'Clear all my plays' }),
  )

  await waitFor(() =>
    expect(
      screen.getByText(/You played nothing in the last 7 days\./),
    ).toBeTruthy(),
  )
  expect(asked.filter((ask) => ask.name === 'ClearPlays')).toHaveLength(1)
})

test('says time listened in minutes, then hours', () => {
  expect(listened(60)).toBe('1 minute')
  expect(listened(59 * 60)).toBe('59 minutes')
  expect(listened(90 * 60)).toBe('1.5 hours')
})
