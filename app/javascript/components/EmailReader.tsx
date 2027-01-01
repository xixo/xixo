import { ActionIcon, Loader, Tooltip } from '@mantine/core'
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
      const full = page.scrollWidth
      let tall = page.scrollHeight
      if (full > wide + 1) {
        const scale =
          wide / (full + Number.parseFloat(getComputedStyle(body).paddingLeft))
        body.style.boxSizing = 'border-box'
        body.style.width = `${wide}px`
        body.style.transformOrigin = '0 0'
        body.style.transform = `scale(${scale})`
        tall = Math.ceil(Math.max(body.scrollHeight, body.offsetHeight) * scale)
        page.style.height = `${tall}px`
        page.style.overflow = 'hidden'
      }
      frame.current.style.height = `${tall}px`
    }
  }

  if (error && !message) return <Failed error={error} retry={refetch} />
  if (!message) return loading ? <Loader size="sm" /> : null

  return (
    <section className="email-reader" aria-label="Message">
      {message.remoteImages > 0 && !remote && (
        <Tooltip label="Show images. The sender can see when you load them.">
          <ActionIcon
            className="email-remote"
            variant="default"
            radius="xl"
            aria-label="Show images"
            onClick={() => setRemote(true)}
          >
            <IconPhoto size={16} />
          </ActionIcon>
        </Tooltip>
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
