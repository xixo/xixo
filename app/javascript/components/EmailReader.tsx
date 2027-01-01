import { Button, Loader, Text } from '@mantine/core'
import { IconPhoto } from '@tabler/icons-react'
import { useRef, useState } from 'react'
import { EmailMessageDocument } from 'xixo'
import { useQuery } from 'xixo/react'
import { Failed } from './Failed'

const SANDBOX = 'allow-same-origin allow-popups allow-popups-to-escape-sandbox'

export function EmailReader({ id }: { id: string }) {
  const [remote, setRemote] = useState(false)
  const frame = useRef<HTMLIFrameElement>(null)
  const { data, loading, error, refetch } = useQuery(EmailMessageDocument, {
    id,
    remoteImages: remote,
  })
  const message = data?.feed?.message

  const fit = () => {
    const page = frame.current?.contentDocument?.documentElement
    if (frame.current && page) {
      const body = page.ownerDocument.body
      const wide = page.clientWidth
      if (page.scrollWidth > wide + 1) {
        body.style.boxSizing = 'border-box'
        body.style.width = `${wide}px`
        body.style.zoom = String(wide / page.scrollWidth)
      }
      frame.current.style.height = `${page.scrollHeight}px`
    }
  }

  if (error && !message) return <Failed error={error} retry={refetch} />
  if (!message) return loading ? <Loader size="sm" /> : null

  return (
    <section className="email-reader" aria-label="Message">
      {message.remoteImages > 0 && !remote && (
        <div className="email-remote">
          <Text size="sm">
            {message.remoteImages === 1
              ? 'This email has 1 image on the web.'
              : `This email has ${message.remoteImages} images on the web.`}{' '}
            The sender can see when you load them.
          </Text>
          <Button
            variant="default"
            size="xs"
            leftSection={<IconPhoto size={15} />}
            onClick={() => setRemote(true)}
          >
            Show images
          </Button>
        </div>
      )}
      <iframe
        ref={frame}
        title="Message"
        className="email-frame"
        sandbox={SANDBOX}
        referrerPolicy="no-referrer"
        srcDoc={message.html}
        onLoad={fit}
      />
    </section>
  )
}
