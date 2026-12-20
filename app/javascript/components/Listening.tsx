import { ActionIcon, Popover, Switch } from '@mantine/core'
import { IconListDetails } from '@tabler/icons-react'
import { useEffect, useState } from 'react'
import { clock } from '../music'
import { chapterAt } from '../skips'
import { usePlayer } from './Player'

const NAPS = [15, 30, 45, 60]

export function Listening() {
  const player = usePlayer()
  const [open, setOpen] = useState(false)
  const chapters = player.times?.chapters ?? []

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
          aria-label="Chapters and sleep timer"
          title="Chapters and sleep timer"
          data-on={open || player.sleep !== null}
          onClick={() => setOpen((was) => !was)}
        >
          <IconListDetails size={20} />
        </ActionIcon>
      </Popover.Target>
      <Popover.Dropdown p="var(--s4)" className="listening">
        {chapters.length > 0 && <Chapters />}
        <div>
          <h3>Stop playing</h3>
          <div className="listening-naps">
            {NAPS.map((minutes) => (
              <button
                key={minutes}
                type="button"
                className="chip"
                data-on={player.sleep === minutes}
                aria-pressed={player.sleep === minutes}
                onClick={() =>
                  player.nap(player.sleep === minutes ? null : minutes)
                }
              >
                {minutes} min
              </button>
            ))}
            <button
              type="button"
              className="chip"
              data-on={player.sleep === 'end'}
              aria-pressed={player.sleep === 'end'}
              onClick={() => player.nap(player.sleep === 'end' ? null : 'end')}
            >
              End of episode
            </button>
          </div>
        </div>
        <Switch
          label="Skip ads"
          checked={player.skips.ads}
          onChange={(event) =>
            player.setSkips({
              ...player.skips,
              ads: event.currentTarget.checked,
            })
          }
        />
        <Switch
          label="Skip silence"
          checked={player.skips.silences}
          onChange={(event) =>
            player.setSkips({
              ...player.skips,
              silences: event.currentTarget.checked,
            })
          }
        />
      </Popover.Dropdown>
    </Popover>
  )
}

function Chapters() {
  const { audio, times } = usePlayer()
  const [now, setNow] = useState(() =>
    chapterAt(times?.chapters, audio.currentTime),
  )

  useEffect(() => {
    const look = () => setNow(chapterAt(times?.chapters, audio.currentTime))
    look()
    audio.addEventListener('timeupdate', look)
    return () => audio.removeEventListener('timeupdate', look)
  }, [audio, times])

  return (
    <div>
      <h3>Chapters</h3>
      <ol className="player-queue">
        {times?.chapters.map((chapter) => (
          <li key={chapter.at}>
            <button
              type="button"
              data-on={chapter === now}
              aria-current={chapter === now ? 'true' : undefined}
              onClick={() => {
                audio.currentTime = chapter.at
              }}
            >
              <span className="player-title">{chapter.title}</span>
              <span className="player-artist figure">{clock(chapter.at)}</span>
            </button>
          </li>
        ))}
      </ol>
    </div>
  )
}
