import { ActionIcon, Popover, Slider } from '@mantine/core'
import {
  IconArrowsShuffle,
  IconMicrophone,
  IconMusic,
  IconPlayerPauseFilled,
  IconPlayerPlayFilled,
  IconPlayerSkipBackFilled,
  IconPlayerSkipForwardFilled,
  IconPlaylist,
  IconRepeat,
  IconRepeatOnce,
  IconRewindBackward15,
  IconRewindForward30,
  IconVolume,
  IconX,
} from '@tabler/icons-react'
import {
  type ComponentType,
  createContext,
  type ReactNode,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react'
import { Link } from 'react-router-dom'
import { KeepPlaceDocument } from 'xixo'
import { useXixo } from 'xixo/react'
import { clock, type Playable } from '../music'
import { type Kept, keptAt, nextSpeed, placeOf, SPEEDS } from '../podcasts'
import {
  AFTER,
  currentOf,
  emptyQueue,
  itemsOf,
  loaded,
  nextOf,
  previousOf,
  type Queue,
  shuffled,
} from '../queue'

const VOLUME = 'xixo.volume'
const SPEED = 'xixo.speed'
const RESTART_AFTER = 3
const KEEP_EVERY = 15
const BACK = 15
const FORWARD = 30

interface Player {
  audio: HTMLAudioElement
  queue: Queue<Playable>
  track: Playable | null
  playing: boolean
  failure: string | null
  play: (tracks: Playable[], at: number | null) => void
  toggle: () => void
  move: (place: number | null) => void
  back: () => void
  skip: (seconds: number) => void
  speed: number
  faster: () => void
  kept: number
  shuffle: () => void
  repeat: () => void
  close: () => void
}

const PlayerContext = createContext<Player | null>(null)

export function usePlayer(): Player {
  const held = useContext(PlayerContext)
  if (!held) throw new Error('usePlayer must be used inside a PlayerProvider')

  return held
}

export function PlayerProvider({ children }: { children: ReactNode }) {
  const client = useXixo()
  const [audio] = useState(() => {
    const made = new Audio()
    made.volume = keptVolume()
    return made
  })
  const [queue, setQueue] = useState<Queue<Playable>>(emptyQueue)
  const [playing, setPlaying] = useState(false)
  const [failure, setFailure] = useState<string | null>(null)
  const held = useRef(queue)
  const places = useRef(new Map<string, Kept>())
  const begin = useRef<number | null>(null)
  const [speed, setSpeed] = useState(keptSpeed)
  const [kept, setKept] = useState(0)

  const keep = useCallback((next: Queue<Playable>) => {
    held.current = next
    setQueue(next)
  }, [])

  const resume = useCallback(() => {
    audio.play().catch((error: Error) => {
      if (error.name === 'NotAllowedError') setPlaying(false)
    })
  }, [audio])

  const remember = useCallback(
    (finished = false) => {
      const episode = currentOf(held.current)?.episode
      if (!episode || begin.current !== null) return

      if (!finished && audio.ended) return

      const last = places.current.get(episode.id)
      const seconds = finished ? 0 : audio.currentTime
      if (!finished && seconds === (last?.seconds ?? 0)) return

      places.current.set(episode.id, keptAt(episode, seconds, finished, last))
      client
        .mutation(
          KeepPlaceDocument,
          { episodeId: episode.id, seconds, finished },
          { outlivesPage: true },
        )
        .toPromise()
        .then(() => setKept((count) => count + 1))
    },
    [audio, client],
  )

  const start = useCallback(
    (next: Queue<Playable>) => {
      const track = currentOf(next)
      if (!track) return

      remember()
      keep(next)
      setFailure(null)
      const { episode } = track
      begin.current = episode
        ? placeOf(episode, places.current.get(episode.id))
        : null
      const rate = episode ? speed : 1
      audio.defaultPlaybackRate = rate
      audio.src = track.url
      audio.playbackRate = rate
      resume()
    },
    [audio, keep, resume, remember, speed],
  )

  const skip = useCallback(
    (seconds: number) => {
      const end = Number.isFinite(audio.duration)
        ? audio.duration
        : Number.POSITIVE_INFINITY
      audio.currentTime = Math.min(
        Math.max(0, audio.currentTime + seconds),
        end,
      )
    },
    [audio],
  )

  const faster = useCallback(() => {
    const next = nextSpeed(speed)
    setSpeed(next)
    window.localStorage.setItem(SPEED, String(next))
    audio.defaultPlaybackRate = next
    audio.playbackRate = next
  }, [audio, speed])

  const move = useCallback(
    (place: number | null) => {
      if (place !== null) start({ ...held.current, index: place })
    },
    [start],
  )

  const back = useCallback(() => {
    const place = previousOf(held.current)

    if (audio.currentTime > RESTART_AFTER || place === null) {
      audio.currentTime = 0
    } else {
      move(place)
    }
  }, [audio, move])

  const toggle = useCallback(() => {
    if (!audio.paused) {
      audio.pause()
    } else if (audio.error) {
      start(held.current)
    } else {
      resume()
    }
  }, [audio, resume, start])

  const close = useCallback(() => {
    remember()
    audio.pause()
    audio.removeAttribute('src')
    audio.load()
    setFailure(null)
    keep({
      ...emptyQueue<Playable>(),
      shuffled: held.current.shuffled,
      repeats: held.current.repeats,
    })
  }, [audio, keep, remember])

  useEffect(() => {
    const on = () => setPlaying(true)
    const off = () => {
      setPlaying(false)
      if (!audio.ended) remember()
    }
    const ready = () => {
      if (begin.current) audio.currentTime = begin.current
      begin.current = null
    }
    const passed = () => {
      const episode = currentOf(held.current)?.episode
      if (!episode) return

      const last = placeOf(episode, places.current.get(episode.id))
      if (Math.abs(audio.currentTime - last) >= KEEP_EVERY) remember()
    }
    const leaving = () => remember()
    const failed = () => {
      if (!audio.getAttribute('src')) return
      setPlaying(false)
      setFailure(
        currentOf(held.current)?.episode
          ? 'This episode cannot be played right now. Save it, or try again later.'
          : 'This song cannot be played here.',
      )
    }
    const ended = () => {
      if (currentOf(held.current)?.episode) {
        remember(true)
        return
      }

      if (held.current.repeats === 'one') {
        audio.currentTime = 0
        resume()
        return
      }

      move(nextOf(held.current))
    }

    audio.addEventListener('play', on)
    audio.addEventListener('pause', off)
    audio.addEventListener('error', failed)
    audio.addEventListener('ended', ended)
    audio.addEventListener('loadedmetadata', ready)
    audio.addEventListener('timeupdate', passed)
    window.addEventListener('pagehide', leaving)

    return () => {
      audio.removeEventListener('play', on)
      audio.removeEventListener('pause', off)
      audio.removeEventListener('error', failed)
      audio.removeEventListener('ended', ended)
      audio.removeEventListener('loadedmetadata', ready)
      audio.removeEventListener('timeupdate', passed)
      window.removeEventListener('pagehide', leaving)
    }
  }, [audio, move, resume, remember])

  useEffect(() => () => audio.pause(), [audio])

  const track = currentOf(queue)
  useMediaKeys(audio, track, {
    next: () => (track?.episode ? skip(FORWARD) : move(nextOf(held.current))),
    back: () => (track?.episode ? skip(-BACK) : back()),
  })

  const player = useMemo<Player>(
    () => ({
      audio,
      queue,
      track: currentOf(queue),
      playing,
      failure,
      play: (tracks, at) => start(loaded(held.current, tracks, at)),
      toggle,
      move,
      back,
      skip,
      speed,
      faster,
      kept,
      shuffle: () => keep(shuffled(held.current)),
      repeat: () =>
        keep({ ...held.current, repeats: AFTER[held.current.repeats] }),
      close,
    }),
    [
      audio,
      queue,
      playing,
      failure,
      start,
      toggle,
      move,
      back,
      skip,
      speed,
      faster,
      kept,
      keep,
      close,
    ],
  )

  return (
    <PlayerContext.Provider value={player}>{children}</PlayerContext.Provider>
  )
}

function keptVolume(): number {
  const held = Number(window.localStorage.getItem(VOLUME) ?? 1)

  return held >= 0 && held <= 1 ? held : 1
}

function keptSpeed(): number {
  const held = Number(window.localStorage.getItem(SPEED))

  return SPEEDS.includes(held) ? held : 1
}

function useMediaKeys(
  audio: HTMLAudioElement,
  track: Playable | null,
  does: { next: () => void; back: () => void },
) {
  const latest = useRef(does)
  latest.current = does

  useEffect(() => {
    const session = navigator.mediaSession
    if (!session || typeof MediaMetadata === 'undefined') return

    session.metadata = track
      ? new MediaMetadata({
          title: track.title,
          artist: track.artist ?? '',
          album: track.album ?? '',
          artwork: track.art
            ? [{ src: new URL(track.art, window.location.href).href }]
            : [],
        })
      : null
  }, [track])

  useEffect(() => {
    const session = navigator.mediaSession
    if (!session) return

    const keys: [MediaSessionAction, MediaSessionActionHandler][] = [
      ['play', () => audio.play()],
      ['pause', () => audio.pause()],
      ['nexttrack', () => latest.current.next()],
      ['previoustrack', () => latest.current.back()],
      [
        'seekto',
        (asked) => {
          if (asked.seekTime !== undefined) audio.currentTime = asked.seekTime
        },
      ],
    ]
    for (const [key, handle] of keys) session.setActionHandler(key, handle)

    return () => {
      for (const [key] of keys) session.setActionHandler(key, null)
    }
  }, [audio])
}

export function Art({
  url,
  size,
  blank: Blank = IconMusic,
}: {
  url: string | null
  size?: number
  blank?: ComponentType<{ size: number }>
}) {
  const [broken, setBroken] = useState<string | null>(null)
  const shape = size ? { width: size, height: size } : undefined

  return url && url !== broken ? (
    <img
      className="art"
      style={shape}
      src={url}
      alt=""
      loading="lazy"
      onError={() => setBroken(url)}
    />
  ) : (
    <span className="art art-blank" style={shape}>
      <Blank size={size ? size * 0.45 : 40} />
    </span>
  )
}

export function PlayerBar() {
  const player = usePlayer()
  const { track, queue, playing } = player
  if (!track) return null

  const Again = queue.repeats === 'one' ? IconRepeatOnce : IconRepeat

  return (
    <section
      className="player"
      aria-label={track.episode ? 'Podcast player' : 'Music player'}
    >
      <div className="player-track">
        <Art
          url={track.art}
          size={48}
          blank={track.episode ? IconMicrophone : undefined}
        />
        <div className="player-names">
          <Link
            className="player-title"
            to={
              track.episode
                ? `/podcasts/${track.episode.podcastId}`
                : `/music/${track.albumKey ?? 'singles'}`
            }
          >
            {track.title}
          </Link>
          <span
            className="player-artist"
            role={player.failure ? 'alert' : undefined}
          >
            {player.failure ?? track.artist}
          </span>
        </div>
      </div>

      <div className="player-middle">
        <div className="player-keys">
          {track.episode ? (
            <>
              <Key
                label={`Speed, ${player.speed} times`}
                on={player.speed !== 1}
                onClick={player.faster}
              >
                <span className="player-speed figure">{player.speed}×</span>
              </Key>
              <Key label="Back 15 seconds" onClick={() => player.skip(-BACK)}>
                <IconRewindBackward15 size={20} />
              </Key>
            </>
          ) : (
            <>
              <Key
                label="Shuffle"
                on={queue.shuffled}
                wide
                onClick={player.shuffle}
              >
                <IconArrowsShuffle size={18} />
              </Key>
              <Key label="Previous song" wide onClick={player.back}>
                <IconPlayerSkipBackFilled size={18} />
              </Key>
            </>
          )}
          <button
            type="button"
            className="player-play"
            aria-label={playing ? 'Pause' : 'Play'}
            onClick={player.toggle}
          >
            {playing ? (
              <IconPlayerPauseFilled size={18} />
            ) : (
              <IconPlayerPlayFilled size={18} />
            )}
          </button>
          {track.episode ? (
            <Key
              label="Forward 30 seconds"
              onClick={() => player.skip(FORWARD)}
            >
              <IconRewindForward30 size={20} />
            </Key>
          ) : (
            <>
              <Key
                label="Next song"
                disabled={nextOf(queue) === null}
                onClick={() => player.move(nextOf(queue))}
              >
                <IconPlayerSkipForwardFilled size={18} />
              </Key>
              <Key
                label={`Repeat, ${queue.repeats}`}
                on={queue.repeats !== 'off'}
                wide
                onClick={player.repeat}
              >
                <Again size={18} />
              </Key>
            </>
          )}
        </div>
        <Position key={track.id} audio={player.audio} />
      </div>

      <div className="player-end">
        {!track.episode && <Upcoming />}
        <Volume audio={player.audio} />
        <Key label="Close the player" onClick={player.close}>
          <IconX size={18} />
        </Key>
      </div>
    </section>
  )
}

function Key({
  label,
  on,
  wide,
  disabled,
  onClick,
  children,
}: {
  label: string
  on?: boolean
  wide?: boolean
  disabled?: boolean
  onClick?: () => void
  children: ReactNode
}) {
  return (
    <ActionIcon
      variant="transparent"
      className={wide ? 'player-key player-wide' : 'player-key'}
      aria-label={label}
      title={label}
      aria-pressed={on}
      data-on={on}
      disabled={disabled}
      onClick={onClick}
    >
      {children}
    </ActionIcon>
  )
}

function Position({ audio }: { audio: HTMLAudioElement }) {
  const [time, setTime] = useState(audio.currentTime)
  const [length, setLength] = useState(0)
  const [dragged, setDragged] = useState<number | null>(null)

  useEffect(() => {
    const look = () => {
      setTime(audio.currentTime)
      setLength(Number.isFinite(audio.duration) ? audio.duration : 0)
    }
    const events = ['timeupdate', 'durationchange', 'seeked', 'emptied']

    look()
    for (const event of events) audio.addEventListener(event, look)
    return () => {
      for (const event of events) audio.removeEventListener(event, look)
    }
  }, [audio])

  const shown = dragged ?? time

  return (
    <div className="player-position">
      <span className="figure">{clock(shown)}</span>
      <Slider
        size={4}
        thumbSize={12}
        thumbLabel="Position"
        label={null}
        min={0}
        max={Math.max(length, 1)}
        step={1}
        disabled={length === 0}
        value={Math.min(shown, Math.max(length, 1))}
        onChange={setDragged}
        onChangeEnd={(value) => {
          audio.currentTime = value
          setTime(value)
          setDragged(null)
        }}
      />
      <span className="figure">{clock(length)}</span>
    </div>
  )
}

function Volume({ audio }: { audio: HTMLAudioElement }) {
  const [level, setLevel] = useState(audio.volume)

  return (
    <div className="player-volume">
      <IconVolume size={18} aria-hidden />
      <Slider
        size={4}
        thumbSize={12}
        thumbLabel="Volume"
        label={null}
        min={0}
        max={1}
        step={0.01}
        value={level}
        onChange={(value) => {
          audio.volume = value
          setLevel(value)
        }}
        onChangeEnd={(value) =>
          window.localStorage.setItem(VOLUME, String(value))
        }
      />
    </div>
  )
}

function Upcoming() {
  const { queue, move } = usePlayer()
  const [open, setOpen] = useState(false)
  const items = itemsOf(queue)

  return (
    <Popover
      opened={open}
      onChange={setOpen}
      position="top-end"
      width={340}
      shadow="md"
    >
      <Popover.Target>
        <ActionIcon
          variant="transparent"
          className="player-key"
          aria-label="Queue"
          title="Queue"
          data-on={open}
          onClick={() => setOpen((was) => !was)}
        >
          <IconPlaylist size={20} />
        </ActionIcon>
      </Popover.Target>
      <Popover.Dropdown p="var(--s2)">
        <ol className="player-queue">
          {items.map((item, place) => (
            <li key={item.id}>
              <button
                type="button"
                data-on={place === queue.index}
                aria-current={place === queue.index ? 'true' : undefined}
                onClick={() => move(place)}
              >
                <span className="player-title">{item.title}</span>
                <span className="player-artist">{item.artist}</span>
              </button>
            </li>
          ))}
        </ol>
      </Popover.Dropdown>
    </Popover>
  )
}
