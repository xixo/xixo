import {
  IconPlayerPauseFilled,
  IconPlayerPlayFilled,
} from '@tabler/icons-react'
import type { EpisodeFieldsFragment, PodcastCardFragment } from 'xixo'
import { playableEpisode } from '../podcasts'
import { usePlayer } from './Player'

export function PlayKey({
  episode,
  show,
}: {
  episode: EpisodeFieldsFragment
  show: PodcastCardFragment
}) {
  const player = usePlayer()
  const track = playableEpisode(episode, show)
  const here = player.track?.id === track.id
  const playing = here && player.playing

  return (
    <button
      type="button"
      className="episode-key"
      data-on={here}
      aria-label={`${playing ? 'Pause' : 'Play'} ${episode.title}`}
      onClick={() => (here ? player.toggle() : player.play([track], 0))}
    >
      {playing ? (
        <IconPlayerPauseFilled size={18} />
      ) : (
        <IconPlayerPlayFilled size={18} />
      )}
    </button>
  )
}
