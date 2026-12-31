import { ActionIcon, Popover, Slider } from '@mantine/core'
import {
  IconArrowsShuffle,
  IconCast,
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
  type CSSProperties,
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
import {
  EpisodeTimesDocument,
  KeepPlaceDocument,
  RecordPlayDocument,
  UpNextDocument,
} from 'xixo'
import { useXixo } from 'xixo/react'
import {
  type Casting,
  castFrom,
  castLink,
  remoteOf,
  useCasting,
} from '../casting'
import { artistPath } from '../library'
import { clock, type Playable } from '../music'
import { counts, type Heard, heardFrom, moved, playOf } from '../plays'
import {
  type Kept,
  keptAt,
  nextSpeed,
  placeOf,
  playableEpisode,
  SPEEDS,
} from '../podcasts'
import {
  AFTER,
  added,
  currentOf,
  emptyQueue,
  itemsOf,
  loaded,
  nextOf,
  previousOf,
  type Queue,
  removed,
  shuffled,
} from '../queue'
import { type Jump, jumpAt, jumpsIn, type Times, timedFor } from '../skips'
import { useTone } from '../tone'
import { Listening } from './Listening'
import { STARTED } from './VideoPlayer'

const VOLUME = 'xixo.volume'
const SPEED = 'xixo.speed'
const SKIPS = 'xixo.skips'
const NOTE_FOR = 8000
const RESTART_AFTER = 3
const KEEP_EVERY = 15
const BACK = 15
const FORWARD = 30

export type Nap = number | 'end' | null

export interface Wants {
  ads: boolean
  silences: boolean
}

interface Player {
  audio: HTMLAudioElement
  queue: Queue<Playable>
  track: Playable | null
  playing: boolean
  failure: string | null
  play: (tracks: Playable[], at: number | null) => void
  line: (tracks: Playable[], next: boolean) => void
  drop: (place: number) => void
  toggle: () => void
  move: (place: number | null) => void
  back: () => void
  skip: (seconds: number) => void
  speed: number
  faster: () => void
  kept: number
  playFrom: (track: Playable, seconds: number) => void
  times: Times | null
  skips: Wants
  setSkips: (wants: Wants) => void
  skipped: Jump | null
  playSkipped: () => void
  sleep: Nap
  nap: (chosen: Nap) => void
  casting: { offered: boolean; state: Casting }
  cast: () => void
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
  const [times, setTimes] = useState<Times | null>(null)
  const [skips, setWants] = useState(keptSkips)
  const [skipped, setSkipped] = useState<Jump | null>(null)
  const [sleep, setSleep] = useState<Nap>(null)
  const spared = useRef(new Set<number>())
  const heard = useRef<Heard | null>(null)
  const turn = useRef(0)
  const jumps = useMemo(() => jumpsIn(times, skips), [times, skips])

  const setSkips = useCallback((wants: Wants) => {
    setWants(wants)
    window.localStorage.setItem(SKIPS, JSON.stringify(wants))
  }, [])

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

  const tell = useCallback(
    (finished = false, ending = true) => {
      const held = heard.current
      if (!held) return
      if (ending) heard.current = null
      if (!counts(held.seconds, audio.duration)) return

      client
        .mutation(RecordPlayDocument, playOf(held, audio.duration, finished), {
          outlivesPage: true,
          quiet: true,
        })
        .toPromise()
    },
    [audio, client],
  )

  const learn = useCallback(
    async (track: Playable) => {
      const mine = ++turn.current
      setTimes(null)
      setSkipped(null)
      spared.current = new Set()
      if (!track.episode) return

      const { data } = await client
        .query(
          EpisodeTimesDocument,
          { id: track.episode.id },
          { requestPolicy: 'network-only' },
        )
        .toPromise()
      if (mine === turn.current && data?.episode)
        setTimes(timedFor(data.episode, track.url))
    },
    [client],
  )

  const start = useCallback(
    (next: Queue<Playable>, from?: number) => {
      const track = currentOf(next)
      if (!track) return

      remember()
      tell()
      heard.current = heardFrom(track)
      keep(next)
      setFailure(null)
      const { episode } = track
      begin.current = episode
        ? (from ?? placeOf(episode, places.current.get(episode.id)))
        : null
      learn(track).catch(() => setTimes(null))
      const rate = episode ? speed : 1
      audio.defaultPlaybackRate = rate

      if (remoteOf(audio)?.state === 'connected') {
        castLink(client, track.url)
          .catch(() => null)
          .then((link) => {
            if (currentOf(held.current)?.id !== track.id) return
            audio.src = link ?? track.url
            audio.playbackRate = rate
            resume()
          })
        return
      }

      audio.src = track.url
      audio.playbackRate = rate
      resume()
    },
    [audio, client, keep, resume, remember, tell, speed, learn],
  )

  const { offered, state: castState } = useCasting(audio)
  const casting = useMemo(
    () => ({ offered, state: castState }),
    [offered, castState],
  )
  const cast = useCallback(() => {
    const track = currentOf(held.current)
    if (!track) return

    castFrom(audio, client, track.url).then((told) => {
      if (told) setFailure(told)
    })
  }, [audio, client])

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

  const playFrom = useCallback(
    (track: Playable, seconds: number) => {
      if (currentOf(held.current)?.id !== track.id || audio.error) {
        start(loaded(held.current, [track], 0), seconds)
        return
      }

      if (begin.current === null) audio.currentTime = seconds
      else begin.current = seconds
      resume()
    },
    [audio, resume, start],
  )

  const playSkipped = useCallback(() => {
    if (!skipped) return

    spared.current.add(skipped.from)
    audio.currentTime = skipped.from
    setSkipped(null)
  }, [audio, skipped])

  const follow = useCallback(async () => {
    const done = currentOf(held.current)?.episode?.id
    if (sleep === 'end') {
      setSleep(null)
      return
    }

    const { data } = await client
      .query(UpNextDocument, {}, { requestPolicy: 'network-only' })
      .toPromise()
    const next = data?.upNext.find((episode) => episode.id !== done)
    if (!next || currentOf(held.current)?.episode?.id !== done) return
    if (!audio.paused && !audio.ended) return

    start(loaded(held.current, [playableEpisode(next, next.podcast)], 0))
  }, [audio, client, sleep, start])

  useEffect(() => {
    if (typeof sleep !== 'number') return

    const timer = window.setTimeout(() => {
      audio.pause()
      setSleep(null)
    }, sleep * 60_000)
    return () => window.clearTimeout(timer)
  }, [audio, sleep])

  useEffect(() => {
    if (!skipped) return

    const timer = window.setTimeout(() => setSkipped(null), NOTE_FOR)
    return () => window.clearTimeout(timer)
  }, [skipped])

  useEffect(() => {
    if (jumps.length === 0) return

    const look = () => {
      if (audio.paused || begin.current !== null) return

      const jump = jumpAt(jumps, audio.currentTime, spared.current)
      if (!jump) return

      audio.currentTime = Number.isFinite(audio.duration)
        ? Math.min(jump.to, audio.duration - 1)
        : jump.to
      if (jump.kind === 'ad') setSkipped(jump)
    }
    const timer = window.setInterval(look, 200)
    audio.addEventListener('timeupdate', look)
    return () => {
      window.clearInterval(timer)
      audio.removeEventListener('timeupdate', look)
    }
  }, [audio, jumps])

  const close = useCallback(() => {
    turn.current += 1
    setTimes(null)
    setSkipped(null)
    setSleep(null)
    remember()
    tell()
    audio.pause()
    audio.removeAttribute('src')
    audio.load()
    setFailure(null)
    keep({
      ...emptyQueue<Playable>(),
      shuffled: held.current.shuffled,
      repeats: held.current.repeats,
    })
  }, [audio, keep, remember, tell])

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
      if (heard.current) heard.current = moved(heard.current, audio.currentTime)
      const episode = currentOf(held.current)?.episode
      if (!episode) return

      const last = placeOf(episode, places.current.get(episode.id))
      if (Math.abs(audio.currentTime - last) >= KEEP_EVERY) remember()
    }
    const leaving = () => {
      remember()
      tell(false, false)
    }
    const sought = () => {
      if (heard.current)
        heard.current = { ...heard.current, at: audio.currentTime }
    }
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
      tell(true)
      if (currentOf(held.current)?.episode) {
        remember(true)
        follow().catch(() => setPlaying(false))
        return
      }

      if (held.current.repeats === 'one') {
        const again = currentOf(held.current)
        if (again) heard.current = heardFrom(again)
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
    audio.addEventListener('seeked', sought)
    window.addEventListener('pagehide', leaving)
    const quiet = () => audio.pause()
    window.addEventListener(STARTED, quiet)

    return () => {
      window.removeEventListener(STARTED, quiet)
      audio.removeEventListener('play', on)
      audio.removeEventListener('pause', off)
      audio.removeEventListener('error', failed)
      audio.removeEventListener('ended', ended)
      audio.removeEventListener('loadedmetadata', ready)
      audio.removeEventListener('timeupdate', passed)
      audio.removeEventListener('seeked', sought)
      window.removeEventListener('pagehide', leaving)
    }
  }, [audio, move, resume, remember, tell, follow])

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
      line: (tracks, next) => {
        if (tracks.length === 0) return
        if (currentOf(held.current)) {
          keep(added(held.current, tracks, next, (track) => track.id))
        } else {
          start(loaded(held.current, tracks, 0))
        }
      },
      drop: (place) => keep(removed(held.current, place)),
      toggle,
      move,
      back,
      skip,
      speed,
      faster,
      kept,
      playFrom,
      times,
      skips,
      setSkips,
      skipped,
      playSkipped,
      sleep,
      nap: setSleep,
      casting,
      cast,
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
      playFrom,
      times,
      skips,
      setSkips,
      skipped,
      playSkipped,
      sleep,
      casting,
      cast,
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

function keptSkips(): Wants {
  try {
    const held = JSON.parse(window.localStorage.getItem(SKIPS) ?? '{}')
    return { ads: held.ads !== false, silences: held.silences === true }
  } catch {
    return { ads: true, silences: false }
  }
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

export interface Drawn {
  words: string
  seed: number
  centered?: boolean
}

export function Art({
  url,
  size,
  blank: Blank = IconMusic,
  drawn,
}: {
  url: string | null
  size?: number
  blank?: ComponentType<{ size: number }>
  drawn?: Drawn
}) {
  const [broken, setBroken] = useState<string | null>(null)
  const shape = size ? { width: size, height: size } : undefined

  if (drawn && (!url || url === broken)) {
    return (
      <span
        className="art art-drawn"
        data-centered={drawn.centered === true}
        style={{ ...shape, '--hue': drawn.seed } as CSSProperties}
        aria-hidden
      >
        <span>{drawn.words}</span>
      </span>
    )
  }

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
  const tone = useTone(track?.art ?? null)
  if (!track) return null

  const Again = queue.repeats === 'one' ? IconRepeatOnce : IconRepeat

  return (
    <section
      className="player"
      style={{ '--cover': tone } as CSSProperties}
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
                ? `/podcasts/${track.episode.podcastId}/${track.episode.id}`
                : `/music/${track.albumKey ?? 'singles'}`
            }
          >
            {track.title}
          </Link>
          <span
            className="player-artist"
            role={player.failure ? 'alert' : undefined}
          >
            {player.failure ??
              (player.skipped ? (
                <button
                  type="button"
                  className="player-skipped"
                  onClick={player.playSkipped}
                >
                  Skipped an ad. Play it
                </button>
              ) : track.artist ? (
                <Link
                  className="player-by"
                  to={
                    track.episode
                      ? `/podcasts/${track.episode.podcastId}`
                      : artistPath(track.artist)
                  }
                >
                  {track.artist}
                </Link>
              ) : null)}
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
        {track.episode ? <Listening /> : <Upcoming />}
        <Volume audio={player.audio} />
        {player.casting.offered && (
          <Key
            label={
              player.casting.state === 'disconnected'
                ? 'Play on a speaker or a TV'
                : 'Playing on a speaker or a TV'
            }
            on={player.casting.state !== 'disconnected'}
            onClick={player.cast}
          >
            <IconCast size={18} />
          </Key>
        )}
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
  const { queue, move, drop } = usePlayer()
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
              {place !== queue.index && (
                <ActionIcon
                  variant="transparent"
                  className="player-drop"
                  aria-label={`Remove ${item.title}`}
                  title="Remove"
                  onClick={() => drop(place)}
                >
                  <IconX size={16} />
                </ActionIcon>
              )}
            </li>
          ))}
        </ol>
      </Popover.Dropdown>
    </Popover>
  )
}
