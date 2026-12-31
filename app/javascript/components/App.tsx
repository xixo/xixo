import { Button, Loader, Popover } from '@mantine/core'
import type { Account } from '@masks/client'
import { IconMicrophone, IconPlus } from '@tabler/icons-react'
import { useEffect, useState } from 'react'
import { Navigate, Route, Routes, useLocation } from 'react-router-dom'
import { useSession } from '../hooks/useSession'
import { useTitle } from '../hooks/useTitle'
import { toned, toneOf } from '../looks'
import { AddPanel, AddProvider, useAdd } from './Add'
import { Ask, AskWith } from './Ask'
import { Asks } from './Asks'
import { Audit } from './Audit'
import { Catalog } from './Catalog'
import { Connection } from './Connection'
import { SenderPage } from './Email'
import { EpisodePage } from './EpisodePage'
import { Fallen } from './Fallen'
import { Front } from './Front'
import { FrontDoorProvider } from './FrontDoor'
import { Health } from './Health'
import { Hunt } from './Hunt'
import { ItemDetail } from './ItemDetail'
import { LinkApproval } from './LinkApproval'
import { Lost } from './Lost'
import { Mark } from './Mark'
import { AlbumPage, ArtistPage, Music } from './Music'
import { Art, PlayerBar, PlayerProvider, usePlayer } from './Player'
import { PodcastPage, Podcasts } from './Podcasts'
import { Resources } from './Resources'
import { SayProvider } from './Say'
import { Preferences, Settings, SignedIn } from './Settings'
import { Shared } from './Shared'
import { Todos } from './Todos'
import { UploadsProvider } from './Uploads'
import { ShownPage, Videos } from './Videos'

const BEAT = 2100

const VERBS: [string, string][] = [
  ['make', 'doc'],
  ['see', 'image'],
  ['watch', 'calendar'],
  ['read', 'pdf'],
  ['write', 'text'],
  ['send', 'email'],
  ['take', 'calendar'],
  ['share', 'contact'],
  ['keep', 'file'],
]

export function App() {
  const { account, status, loading, login, logout, logoutEverywhere, connect } =
    useSession()

  if (loading) {
    return (
      <div className="gate">
        <Loader color="var(--accent)" />
      </div>
    )
  }

  if (!account) {
    return (
      <Gate
        unconnected={status?.state === 'handshake_required'}
        enter={status?.state === 'handshake_required' ? connect : login}
      />
    )
  }

  return (
    <SayProvider>
      <UploadsProvider>
        <AddProvider>
          <PlayerProvider>
            <Shell
              account={account}
              who={account.nickname ?? account.name ?? account.email ?? 'you'}
              tenant={account.tenant?.name}
              logout={logout}
              logoutEverywhere={logoutEverywhere}
            />
          </PlayerProvider>
        </AddProvider>
      </UploadsProvider>
    </SayProvider>
  )
}

function Gate({
  unconnected,
  enter,
}: {
  unconnected: boolean
  enter: () => void
}) {
  useTitle('Sign in')

  return (
    <div className="gate">
      <div className="gate-inner">
        <div className="gate-mark">
          <Mark size={92} bare />
        </div>

        <p className="gate-word">xixo.network</p>

        <Yours />

        <Button
          mt="var(--s6)"
          size="md"
          color="#fff"
          c="var(--brand)"
          onClick={enter}
          styles={{ root: { fontWeight: 600, paddingInline: 'var(--s5)' } }}
        >
          {unconnected ? 'Get started…' : 'Sign in'}
        </Button>
      </div>
    </div>
  )
}

function Yours() {
  const [at, setAt] = useState(0)

  useEffect(() => {
    const tick = setInterval(
      () => setAt((was) => (was + 1) % VERBS.length),
      BEAT,
    )

    return () => clearInterval(tick)
  }, [])

  return (
    <p className="gate-line">
      <span className="offscreen">
        Yours to {VERBS.map(([word]) => word).join(', ')}
      </span>
      <span aria-hidden>Yours to </span>
      <span className="gate-slot" aria-hidden>
        {VERBS.map(([word, family], index) => (
          <span key={word} className="gate-layer" data-on={index === at}>
            <span className="gate-verb" style={toned(toneOf(family))}>
              {word}
            </span>
            …
          </span>
        ))}
      </span>
    </p>
  )
}

function Shell({
  account,
  who,
  tenant,
  logout,
  logoutEverywhere,
}: {
  account: Account
  who: string
  tenant?: string | null
  logout: () => void
  logoutEverywhere: () => void
}) {
  const location = useLocation()

  return (
    <FrontDoorProvider>
      <div className="shell">
        <Connection />
        <Shared />

        <main className="shell-main">
          <Fallen key={location.pathname}>
            <Routes>
              <Route path="/" element={<Catalog />} />
              <Route path="/items/:id" element={<ItemDetail />} />
              <Route path="/ask" element={<Ask />} />
              <Route path="/asks" element={<Asks />} />
              <Route path="/todos" element={<Todos />} />
              <Route path="/email/:address" element={<SenderPage />} />
              <Route path="/music" element={<Music />} />
              <Route path="/music/:key" element={<AlbumPage />} />
              <Route path="/music/artist/:name" element={<ArtistPage />} />
              <Route path="/videos" element={<Videos />} />
              <Route path="/videos/:key" element={<ShownPage />} />
              <Route path="/podcasts" element={<Podcasts />} />
              <Route path="/podcasts/:id" element={<PodcastPage />} />
              <Route path="/podcasts/:id/:episode" element={<EpisodePage />} />
              <Route path="/settings" element={<Settings />}>
                <Route index element={<Navigate to="preferences" replace />} />
                <Route path="preferences" element={<Preferences />} />
                <Route
                  path="account"
                  element={
                    <SignedIn
                      account={account}
                      who={who}
                      tenant={tenant}
                      logout={logout}
                      logoutEverywhere={logoutEverywhere}
                    />
                  }
                />
                <Route path="resources" element={<Resources />} />
                <Route path="resources/:id" element={<Resources />} />
                <Route path="activity" element={<Audit />} />
                <Route path="health" element={<Health />} />
                <Route
                  path="problems"
                  element={<Navigate to="/settings/health" replace />}
                />
                <Route
                  path="updates"
                  element={<Navigate to="/settings/resources" replace />}
                />
              </Route>
              <Route path="/link/:code" element={<LinkApproval />} />
              <Route path="/:slug" element={<Catalog />} />
              <Route path="*" element={<Lost />} />
            </Routes>
          </Fallen>
        </main>

        <Dock account={account} who={who} />
      </div>
    </FrontDoorProvider>
  )
}

export function Dock({ account, who }: { account: Account; who: string }) {
  const { pathname } = useLocation()
  const { track, playing, failure } = usePlayer()
  const [openedOn, setOpenedOn] = useState<string | null>(null)
  const opened = openedOn === pathname

  return (
    <div className="dock">
      {(opened || failure) && <PlayerBar />}
      <header className="bar">
        <Front account={account} who={who} />
        {pathname === '/ask' ? <AskWith /> : <Hunt />}
        {track && (
          <button
            type="button"
            className="bar-key bar-playing"
            data-paused={!playing}
            aria-label={`${playing ? 'Playing' : 'Paused'}: ${track.title}`}
            title={track.title}
            aria-expanded={opened}
            onClick={() => setOpenedOn(opened ? null : pathname)}
          >
            <Art
              url={track.art}
              size={32}
              blank={track.episode ? IconMicrophone : undefined}
            />
          </button>
        )}
        <AddKey />
      </header>
    </div>
  )
}

function AddKey() {
  const { opened, open, close } = useAdd()

  return (
    <Popover
      opened={opened}
      onChange={(next) => !next && close()}
      position="top-end"
      offset={14}
      radius={18}
      classNames={{ dropdown: 'dock-panel' }}
      trapFocus
      returnFocus
    >
      <Popover.Target>
        <button
          type="button"
          className="bar-key"
          aria-label="Add"
          onClick={() => (opened ? close() : open())}
        >
          <IconPlus size={22} />
        </button>
      </Popover.Target>
      <Popover.Dropdown p="var(--s3)">
        <AddPanel />
      </Popover.Dropdown>
    </Popover>
  )
}
