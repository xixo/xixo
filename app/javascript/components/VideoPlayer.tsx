import { IconCast, IconX } from '@tabler/icons-react'
import { useEffect, useState } from 'react'
import { createPortal } from 'react-dom'
import { useXixo } from 'xixo/react'
import { castFrom, useCasting } from '../casting'

export interface Video {
  id: string
  title: string
  contentType: string
  contentUrl: string
}

interface Held {
  id: string
  role: string
  filename: string
  contentType?: string | null
  contentUrl: string
  goneAt?: unknown
}

export const STARTED = 'xixo:video'
export const OPENS_WITHIN = 60_000

const CUT = new Set([
  'video/x-matroska',
  'video/x-msvideo',
  'video/avi',
  'video/x-ms-wmv',
  'video/x-flv',
])
const PLAYLIST = 'application/vnd.apple.mpegurl'
const SURROUND = 'audio/mp4; codecs="ac-3"'

export function videoOf(
  references: Held[],
  title?: string | null,
): Video | null {
  const held = references.find(
    (reference) =>
      reference.role === 'original' &&
      !reference.goneAt &&
      reference.contentType?.startsWith('video/'),
  )
  if (!held?.contentType) return null

  return {
    id: held.id,
    title: title || held.filename,
    contentType: held.contentType,
    contentUrl: held.contentUrl,
  }
}

export function streamOf(video: Video): string | null {
  const found = /^\/references\/(\d+)\/content$/.exec(video.contentUrl)

  return found && CUT.has(video.contentType)
    ? `/references/${found[1]}/stream`
    : null
}

export function VideoPlayer({
  video,
  onClose,
}: {
  video: Video
  onClose: () => void
}) {
  const client = useXixo()
  const [shown, setShown] = useState<HTMLVideoElement | null>(null)
  const [failure, setFailure] = useState<string | null>(null)
  const [direct, setDirect] = useState(false)
  const [told, setTold] = useState<string | null>(null)
  const casting = useCasting(shown)

  useEffect(() => {
    const leave = (event: KeyboardEvent) => {
      if (event.key === 'Escape') onClose()
    }
    window.addEventListener('keydown', leave)
    return () => window.removeEventListener('keydown', leave)
  }, [onClose])

  useEffect(() => {
    if (!shown) return

    let ended = false
    let parts: { destroy: () => void } | null = null

    const refuse = (words: string) => {
      if (ended) return
      ended = true
      setFailure(words)
    }
    const fail = (words: string) => {
      if (ended) return
      refuse(words)
      window.reportError?.(new Error(`Playback: ${words}`))
    }
    const broke = () =>
      fail(shown.error?.message || 'This browser cannot play this file.')
    const waiting = window.setTimeout(() => {
      if (shown.readyState < 2)
        fail(`A ${video.contentType} file did not open in 60 seconds.`)
    }, OPENS_WITHIN)

    const start = async () => {
      const stream = streamOf(video)
      if (!stream) {
        shown.src = video.contentUrl
        setDirect(true)
        return
      }

      const native = shown.canPlayType(PLAYLIST) !== ''
      const address =
        shown.canPlayType(SURROUND) === '' ? `${stream}?plain=1` : stream
      const answered = await fetch(address, { credentials: 'same-origin' })
      if (ended) return

      if (answered.status === 422 || answered.status === 502) {
        refuse((await answered.text()).slice(0, 300))
        return
      }

      if (!answered.ok || native) {
        shown.src = answered.ok ? address : video.contentUrl
        setDirect(true)
        return
      }

      const { default: Hls } = await import('hls.js')
      if (ended) return

      if (!Hls.isSupported()) {
        shown.src = video.contentUrl
        return
      }

      const held = new Hls({ enableWorker: false })
      held.on(Hls.Events.ERROR, (_event, told) => {
        if (told.fatal)
          fail(`xixo could not play this in parts: ${told.details}.`)
      })
      held.loadSource(address)
      held.attachMedia(shown)
      parts = held
    }

    window.dispatchEvent(new Event(STARTED))
    shown.addEventListener('error', broke)
    start().catch((error: unknown) =>
      fail(error instanceof Error ? error.message : String(error)),
    )

    return () => {
      ended = true
      window.clearTimeout(waiting)
      shown.removeEventListener('error', broke)
      parts?.destroy()
      shown.removeAttribute('src')
      shown.load()
    }
  }, [video, shown])

  return createPortal(
    <div
      className="video-screen"
      role="dialog"
      aria-modal="true"
      aria-label={video.title}
    >
      <header className="video-bar">
        <span className="video-name">{video.title}</span>
        {direct && casting.offered && (
          <button
            type="button"
            className="video-close"
            aria-label={
              casting.state === 'disconnected'
                ? 'Play on a TV'
                : 'Playing on a TV'
            }
            aria-pressed={casting.state !== 'disconnected'}
            data-on={casting.state !== 'disconnected'}
            onClick={() => {
              setTold(null)
              if (shown) castFrom(shown, client, video.contentUrl).then(setTold)
            }}
          >
            <IconCast size={20} aria-hidden />
          </button>
        )}
        <button
          type="button"
          className="video-close"
          aria-label="Close"
          onClick={onClose}
        >
          <IconX size={20} aria-hidden />
        </button>
      </header>
      {told && !failure && (
        <p className="video-told" role="status">
          {told}
        </p>
      )}
      {failure && (
        <div className="video-failed" role="alert">
          <strong>Could not play this</strong>
          <p>{failure}</p>
        </div>
      )}
      <video
        ref={setShown}
        className="video-picture"
        controls
        autoPlay
        playsInline
        hidden={failure !== null}
      />
    </div>,
    document.body,
  )
}
