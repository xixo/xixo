import { useEffect, useState } from 'react'
import { CastLinksDocument, type XixoClient } from 'xixo'

export type Casting = RemotePlaybackState

export function remoteOf(
  media: HTMLMediaElement | null,
): RemotePlayback | null {
  if (!media || !('remote' in media) || media.disableRemotePlayback) return null

  return media.remote ?? null
}

export function linked(media: HTMLMediaElement): boolean {
  return new URL(
    media.currentSrc || media.src,
    window.location.href,
  ).pathname.startsWith('/cast/')
}

export async function castLink(
  client: XixoClient,
  path: string,
): Promise<string | null> {
  const { data } = await client
    .query(
      CastLinksDocument,
      { paths: [path] },
      { requestPolicy: 'network-only' },
    )
    .toPromise()
  const url = data?.castLinks[0]?.url

  return url ? new URL(url, window.location.origin).href : null
}

export async function swap(media: HTMLMediaElement, link: string) {
  const reached = media.currentTime
  const going = !media.paused && !media.ended
  const rate = media.playbackRate

  media.src = link
  media.currentTime = reached
  media.playbackRate = rate
  if (going) await media.play().catch(() => undefined)
}

export async function castFrom(
  media: HTMLMediaElement,
  client: XixoClient,
  path: string,
): Promise<string | null> {
  const remote = remoteOf(media)
  if (!remote) return 'This browser cannot play on another screen.'

  if (!linked(media)) {
    const link = await castLink(client, path).catch(() => null)
    if (!link) return 'xixo could not make a link to play this.'

    await swap(media, link)
  }

  try {
    await remote.prompt()
  } catch (error) {
    const name = error instanceof Error ? error.name : ''
    if (name === 'NotAllowedError' && remote.state === 'disconnected')
      return 'Press the button again to choose where to play.'
    if (name === 'NotSupportedError')
      return 'This browser cannot play this on another screen.'
  }

  return null
}

export function useCasting(media: HTMLMediaElement | null) {
  const [offered, setOffered] = useState(false)
  const [state, setState] = useState<Casting>('disconnected')

  useEffect(() => {
    const remote = remoteOf(media)
    if (!remote) return

    let watched: number | undefined
    let over = false
    const changed = () => setState(remote.state)

    setState(remote.state)
    remote
      .watchAvailability((available) => setOffered(available))
      .then((id) => {
        if (over) remote.cancelWatchAvailability(id).catch(() => undefined)
        else watched = id
      })
      .catch(() => setOffered(true))
    remote.addEventListener('connecting', changed)
    remote.addEventListener('connect', changed)
    remote.addEventListener('disconnect', changed)

    return () => {
      over = true
      if (watched !== undefined)
        remote.cancelWatchAvailability(watched).catch(() => undefined)
      remote.removeEventListener('connecting', changed)
      remote.removeEventListener('connect', changed)
      remote.removeEventListener('disconnect', changed)
    }
  }, [media])

  return { offered: offered || state !== 'disconnected', state }
}
