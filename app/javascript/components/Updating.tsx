import { Button, Group, Loader } from '@mantine/core'
import { IconCheck, IconChevronDown, IconX } from '@tabler/icons-react'
import { useState } from 'react'
import {
  type LinkUpdatesQuery,
  RequestServerUpdateDocument,
  ServerUpdatesDocument,
  type ServerUpdatesQuery,
} from 'xixo'
import { useQuery } from 'xixo/react'
import { ago, dated } from '../when'
import { useAloud } from './Say'
import { Sure } from './Sure'

const CHANNELS = [
  { value: 'releases', label: 'Releases' },
  { value: 'main', label: 'main' },
]

const DONE: Record<string, string> = {
  check: 'Checked for updates',
  pull: 'Pulled',
  swap: 'Updated',
  watch: 'Watched the update',
  rollback: 'Rolled back',
  refuse: 'Refused',
  request: 'Ignored a request',
  update_now: 'Asked to update now',
  pause: 'Paused updates',
  resume: 'Resumed updates',
  roll_back: 'Asked to roll back',
  channel: 'Chose a channel',
}

const PLATFORMS: Record<string, string> = { linux: 'Linux', darwin: 'Mac' }

export type LinkUpdates = NonNullable<LinkUpdatesQuery['linkUpdates']>
export type Rollout = NonNullable<LinkUpdates['rollout']>

export interface Updatable {
  version?: string | null
  seenAt?: string | null
  updateState: string
  connected: boolean
  updatesItself: boolean
  lastUpdatedAt?: string | null
  lastRollback?: string | null
  lastRollbackAt?: string | null
}

const short = (digest?: string | null) =>
  digest ? digest.replace('sha256:', '').slice(0, 12) : ''

const minutes = (seconds: number) => `${Math.round(seconds / 60)} minutes`

const since = (at: string) => {
  const passed = Math.round((Date.now() - new Date(at).getTime()) / 1000)
  if (passed < 60) return 'less than a minute'
  if (passed < 3600) return `${Math.floor(passed / 60)} minutes`
  if (passed < 86400) return `${Math.floor(passed / 3600)} hours`
  return `${Math.floor(passed / 86400)} days`
}

export function rolloutSaid(rollout: Rollout) {
  const version = rollout.version ?? 'the release'

  switch (rollout.phase) {
    case 'waiting_for_server':
      return `The server has run ${version} for ${since(rollout.startedAt)}. The first machines update once it has been healthy for ${minutes(rollout.serverHealthyFor)}.`
    case 'first':
      return rollout.firstMachines
        .map(({ os, resource, arrivedAt }) => {
          const platform = PLATFORMS[os] ?? os
          if (!resource) return `No ${platform} machine can go first.`
          if (arrivedAt)
            return `${resource.name} has been on ${version} for ${since(arrivedAt)}.`
          return `Waiting for ${resource.name} to update, the first ${platform}.`
        })
        .concat(
          `Everyone follows once the first machines have stayed connected for ${minutes(rollout.firstHealthyFor)}.`,
        )
        .join(' ')
    case 'everyone':
      return `Every machine is offered ${version}.`
    case 'done':
      return `Every machine is on ${version}.`
    case 'held':
      return `Stopped: ${rollout.heldReason ?? 'a first machine went back'}.`
    case 'paused':
      return 'Machine updates are paused.'
  }

  return ''
}

export function machineSaid(machine: Updatable, release?: string | null) {
  const running = machine.version ? `xixo link ${machine.version}` : 'xixo link'
  const target =
    release && release !== machine.version ? release : 'the release xixo ships'

  switch (machine.updateState) {
    case 'server':
      return `${running}, updated with the server`
    case 'offline':
      return machine.seenAt
        ? `${running}, offline since ${ago(machine.seenAt)}`
        : `${running}, offline`
    case 'manual':
      return `${running}. Run the link-up command again so it updates itself`
    case 'paused':
      return `${running}, updates paused`
    case 'ahead':
      return `${running}, newer than xixo allows, going back`
    case 'waiting_for_xixo':
      return `${running}, newer than xixo allows. Waiting for xixo to catch up`
    case 'current':
      return `${running}, up to date`
    case 'updating':
      return `${running}, updating to ${target}`
    case 'held':
      return `${running}, held at this version while the rollout is stopped`
    case 'waiting':
      return `${running}, waiting for the rollout`
  }

  return running
}

export function updateFact(machine: Updatable, release?: string | null) {
  if (!machine.version) return null

  const said = machineSaid(machine, release)
  return machine.lastUpdatedAt
    ? `${said}. Updated ${ago(machine.lastUpdatedAt)}`
    : said
}

export function rollbackSaid(machine: Updatable) {
  if (!machine.lastRollback) return null

  return machine.lastRollbackAt
    ? `${machine.lastRollback}, ${ago(machine.lastRollbackAt)}`
    : machine.lastRollback
}

export function steerable(machine: Updatable) {
  return (
    machine.connected &&
    machine.updatesItself &&
    machine.updateState !== 'server' &&
    machine.updateState !== 'manual'
  )
}

export function canGoFirst(machine: Updatable, rollout?: Rollout | null) {
  return (
    steerable(machine) &&
    machine.updateState === 'waiting' &&
    (rollout?.phase === 'waiting_for_server' || rollout?.phase === 'first')
  )
}

export function canUpdateNow(machine: Updatable) {
  return (
    steerable(machine) &&
    ['waiting', 'held', 'updating'].includes(machine.updateState)
  )
}

export function Fleet({
  linked,
  busy,
  onSteer,
}: {
  linked: LinkUpdates
  busy: boolean
  onSteer: (action: string) => void
}) {
  const rollout = linked.rollout
  const paused = rollout?.phase === 'paused'

  return (
    <section className="fleet" aria-label="Machine updates">
      <div>
        <span className="fleet-name">
          {linked.release
            ? `xixo ships xixo link ${linked.release}`
            : 'xixo ships no xixo link'}
        </span>
        <span className="fleet-note">
          {rollout
            ? rolloutSaid(rollout)
            : 'This xixo carries no signed release description, so every machine is offered the build at once.'}
        </span>
      </div>
      {rollout && (
        <Button
          size="xs"
          radius="xl"
          variant="default"
          loading={busy}
          onClick={() => onSteer(paused ? 'resume' : 'pause')}
        >
          {paused ? 'Resume machine updates' : 'Pause machine updates'}
        </Button>
      )}
    </section>
  )
}

type Checked = NonNullable<
  NonNullable<ServerUpdatesQuery['serverUpdates']>['checkedAfterUpdate']
>

function CheckedAfterUpdate({ checked }: { checked?: Checked | null }) {
  if (!checked) return null

  const failed = checked.checks.filter((line) => !line.ok).length
  const heading = !checked.finishedAt
    ? `Checking ${checked.version}`
    : failed > 0
      ? `${failed} of ${checked.checks.length} checks failed on ${checked.version}`
      : `Every check passed on ${checked.version}`

  return (
    <div className="setting">
      <div>
        <div className="setting-name">{heading}</div>
        <ul className="update-checks">
          {checked.checks.map((line) => (
            <li
              key={line.key}
              className={
                line.ok ? 'update-check' : 'update-check update-check-failed'
              }
            >
              {line.ok ? (
                <IconCheck
                  className="update-passed"
                  size={14}
                  stroke={2}
                  aria-label="Passed"
                />
              ) : (
                <IconX
                  className="update-failed"
                  size={14}
                  stroke={2}
                  aria-label="Failed"
                />
              )}
              <span>{line.says}</span>
            </li>
          ))}
        </ul>
      </div>
      <div className="setting-note">
        {ago(checked.finishedAt ?? checked.startedAt)}
      </div>
    </div>
  )
}

export function ServerUpdates() {
  const { data, loading, refetch } = useQuery(ServerUpdatesDocument)
  const ask = useAloud(
    RequestServerUpdateDocument,
    'The updater did not take that.',
  )
  const [rolling, setRolling] = useState(false)
  const [open, setOpen] = useState(false)
  const updates = data?.serverUpdates

  const request = async (action: string, channel?: string) => {
    await ask.execute({ action, channel })
    setTimeout(refetch, 6000)
    refetch()
  }

  if (loading && !data) return <Loader size="sm" color="var(--accent)" />
  if (!updates) return null

  if (updates.manual) {
    return (
      <div className="machine-updates">
        <div className="setting">
          <div>
            <div className="setting-name">
              Updates are manual on this server
            </div>
            <div className="setting-note">
              No updater reports to it. The self-hosting guide sets one up.
            </div>
          </div>
        </div>
        <CheckedAfterUpdate checked={updates.checkedAfterUpdate} />
      </div>
    )
  }

  return (
    <div className="machine-updates">
      <div className="setting">
        <div>
          <div className="setting-name">
            {updates.paused
              ? 'Updates are paused'
              : `Following ${updates.channel === 'main' ? 'every push to main' : 'releases'}`}
          </div>
          <div className="setting-note">
            {updates.checkedAt
              ? `Checked ${ago(updates.checkedAt)}.`
              : 'Not checked yet.'}
          </div>
          {updates.migrationNote && (
            <div className="setting-note">{updates.migrationNote}</div>
          )}
        </div>

        <Group gap="var(--s2)" wrap="wrap" justify="flex-end">
          <div className="switcher" data-wide="true">
            {CHANNELS.map(({ value, label }) => (
              <button
                key={value}
                type="button"
                data-on={updates.channel === value}
                aria-pressed={updates.channel === value}
                onClick={() => request('channel', value)}
              >
                {label}
              </button>
            ))}
          </div>
          <Button
            size="xs"
            radius="xl"
            variant="default"
            loading={ask.loading}
            onClick={() => request(updates.paused ? 'resume' : 'pause')}
          >
            {updates.paused ? 'Resume updates' : 'Pause updates'}
          </Button>
          <Button
            size="xs"
            radius="xl"
            color="brand"
            loading={ask.loading}
            disabled={updates.paused}
            onClick={() => request('update_now')}
          >
            Update now
          </Button>
          <Button
            size="xs"
            radius="xl"
            variant="default"
            color="red"
            disabled={!updates.images.some((image) => image.previous)}
            onClick={() => setRolling(true)}
          >
            Roll back
          </Button>
        </Group>
      </div>

      <CheckedAfterUpdate checked={updates.checkedAfterUpdate} />

      <button
        type="button"
        className="machine-updates-more"
        aria-expanded={open}
        onClick={() => setOpen((held) => !held)}
      >
        What runs, and what the updater did
        <IconChevronDown size={14} stroke={1.8} data-open={open} />
      </button>

      {open && (
        <>
          {updates.images.map((image) => {
            const stale = image.containers.filter((held) => held.stale)

            return (
              <div className="setting" key={image.name}>
                <div>
                  <div className="setting-name">{image.name}</div>
                  <div className="setting-note">
                    {image.revision
                      ? `Commit ${image.revision.slice(0, 8)}`
                      : short(image.current) || 'No build yet'}
                    {image.created && `, built ${dated(image.created)}`}
                    {image.containers.length > 0 &&
                      ` · ${image.containers
                        .map(
                          (held) =>
                            `${held.service ?? held.name} ${held.health ?? held.state}`,
                        )
                        .join(', ')}`}
                  </div>
                </div>

                <div className="setting-note">
                  {image.target
                    ? `Updating to ${short(image.target)}`
                    : stale.length > 0
                      ? `${stale.length} on an older build`
                      : 'Up to date'}
                </div>
              </div>
            )
          })}

          {updates.updater && (
            <div className="setting">
              <div>
                <div className="setting-name">xixo-updater</div>
                <div className="setting-note">
                  {updates.updater.version}
                  {updates.updater.behind &&
                    updates.updater.newestCreated &&
                    ` · ${updates.updater.newest} built ${dated(updates.updater.newestCreated)}`}
                </div>
                {updates.updater.behind && (
                  <div className="setting-note">
                    The updater does not update itself. Change its image tag in
                    the compose file and run docker compose up -d updater
                    updater-gate.
                  </div>
                )}
              </div>

              <div className="setting-note">
                {updates.updater.behind
                  ? `${updates.updater.newest} is newer`
                  : 'Up to date'}
              </div>
            </div>
          )}

          {updates.events.map((event) => (
            <div className="setting" key={`${event.at}-${event.action}`}>
              <div>
                <div className="setting-name">
                  {DONE[event.action] ?? event.action}
                  {event.kind && ` ${event.kind}`}
                  {event.channel && ` ${event.channel}`}
                  {event.by && `, by ${event.by}`}
                </div>
                {event.error && (
                  <div className="setting-note">{event.error}</div>
                )}
              </div>
              <div className="setting-note">{dated(event.at)}</div>
            </div>
          ))}
        </>
      )}

      <Sure
        opened={rolling}
        onClose={() => setRolling(false)}
        onSure={async () => {
          setRolling(false)
          await request('roll_back')
        }}
        title="Roll back this server?"
        verb="Roll back"
        loading={ask.loading}
      >
        Every image goes back to the build before it.{' '}
        {updates.rollbackNote ??
          'A rollback does not undo a migration, so the build before runs against the newer database.'}
      </Sure>
    </div>
  )
}
