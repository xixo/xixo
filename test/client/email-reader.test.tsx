import { screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { expect, test } from 'vitest'
import { EmailReader } from '../../app/javascript/components/EmailReader'
import { fakeClient, show } from './support/screen'

test('an email shows in a sandbox and loads web images only when asked', async () => {
  const { client, asked } = fakeClient({
    EmailMessage: ({ remoteImages }) => ({
      feed: {
        id: '4',
        message: {
          html: remoteImages ? '<p>with images</p>' : '<p>without images</p>',
          remoteImages: 2,
        },
      },
    }),
  })
  show(<EmailReader id="4" />, client)

  const frame = (await screen.findByTitle('Message')) as HTMLIFrameElement
  expect(frame.getAttribute('srcdoc')).toBe('<p>without images</p>')
  expect(frame.getAttribute('sandbox')).not.toContain('allow-scripts')
  expect(screen.getByText(/This email has 2 images on the web\./)).toBeTruthy()

  await userEvent.click(screen.getByRole('button', { name: 'Show images' }))
  await waitFor(() =>
    expect(frame.getAttribute('srcdoc')).toBe('<p>with images</p>'),
  )
  expect(screen.queryByRole('button', { name: 'Show images' })).toBeNull()
  expect(
    asked
      .filter((ask) => ask.name === 'EmailMessage')
      .map((ask) => ask.variables.remoteImages),
  ).toEqual([false, true])
})
