import { Alert, Button, Group, Loader, Stack } from '@mantine/core'
import type { Account } from '@masks/client'
import {
  IconActivity,
  IconArrowUpRight,
  IconDatabase,
  IconHeartbeat,
  IconSettings,
  IconUser,
} from '@tabler/icons-react'
import type { ReactNode } from 'react'
import { Link, Outlet, useLocation } from 'react-router-dom'
import {
  OpenProblemsDocument,
  SetSettingDocument,
  SettingsDocument,
} from 'xixo'
import { useQuery } from 'xixo/react'
import { useTitle } from '../hooks/useTitle'
import { Face } from './Face'
import { Failed } from './Failed'
import { useAloud } from './Say'

const TABS = [
  { to: '/settings/preferences', label: 'Settings', icon: IconSettings },
  { to: '/settings/account', label: 'Account', icon: IconUser },
  { to: '/settings/resources', label: 'Resources', icon: IconDatabase },
  { to: '/settings/activity', label: 'Activity', icon: IconActivity },
]

const HEALTH = {
  to: '/settings/health',
  label: 'Health',
  icon: IconHeartbeat,
}

export function Settings() {
  const { pathname } = useLocation()
  const { data } = useQuery(OpenProblemsDocument)
  const tabs = data?.administrator ? [...TABS, HEALTH] : TABS
  const open = data?.problems?.length ?? 0

  return (
    <div className="settings">
      <nav className="subnav" aria-label="Settings">
        {tabs.map(({ to, label, icon: Icon }) => (
          <Link
            key={to}
            to={to}
            className="subnav-link"
            aria-current={pathname.startsWith(to) ? 'page' : undefined}
          >
            <Icon size={16} />
            {label}
            {to === HEALTH.to && open > 0 && (
              <span className="subnav-count figure">
                {open}
                <span className="offscreen">
                  {open === 1 ? ' open problem' : ' open problems'}
                </span>
              </span>
            )}
          </Link>
        ))}
      </nav>

      <Outlet />
    </div>
  )
}

export function Intro({
  title,
  lead,
  children,
}: {
  title: string
  lead: ReactNode
  children?: ReactNode
}) {
  return (
    <header className="settings-intro">
      <div>
        <h1 className="settings-title">{title}</h1>
        <p className="settings-lead">{lead}</p>
      </div>
      {children && <div className="settings-intro-actions">{children}</div>}
    </header>
  )
}

export function SignedIn({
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
  useTitle('Account')

  const profile = (account as Account & { account_url?: string }).account_url
  const named = account.name ?? who
  const also = [
    account.nickname && account.nickname !== named
      ? `@${account.nickname}`
      : null,
    account.email,
  ].filter(Boolean)

  return (
    <div className="settings-page">
      <Intro
        title="Account"
        lead="Who you are signed in as, and how xixo behaves for you."
      />

      <div className="profile">
        <Face account={account} size={56} />

        <div className="profile-who">
          <div className="profile-name">{named}</div>
          {also.length > 0 && (
            <div className="profile-also">{also.join(' · ')}</div>
          )}
          <div className="profile-note">
            {tenant
              ? `Signed in to ${tenant}. Your name, photo, password and passkeys live in masks, not here.`
              : 'Your name, photo, password and passkeys live in masks, not here.'}
          </div>
        </div>

        {profile && (
          <Button
            component="a"
            href={profile}
            target="_blank"
            rel="noreferrer"
            color="brand"
            rightSection={<IconArrowUpRight size={16} />}
          >
            Manage account
          </Button>
        )}
      </div>

      <div className="panel">
        <div className="setting">
          <div>
            <div className="setting-name">Sign out</div>
            <div className="setting-note">
              Here only, or everywhere masks has signed you in.
            </div>
          </div>

          <Group gap="var(--s2)" wrap="nowrap">
            <Button size="xs" variant="default" onClick={logout}>
              Sign out
            </Button>
            <Button
              size="xs"
              variant="subtle"
              color="gray"
              onClick={logoutEverywhere}
            >
              Everywhere
            </Button>
          </Group>
        </div>
      </div>
    </div>
  )
}

const GROUPS = [
  { level: 'personal', heading: 'Just you' },
  { level: 'shared', heading: 'Everyone on this xixo' },
  { level: 'server', heading: 'This server' },
]

export function Preferences() {
  useTitle('Settings')

  const { data, loading, error, refetch } = useQuery(SettingsDocument)
  const save = useAloud(SetSettingDocument, 'That could not be changed.')

  const settings = data?.settings ?? []
  const stale = /does not carry settings:/.test(error?.message ?? '')

  return (
    <div className="settings-page">
      <Intro title="Settings" lead="How xixo behaves." />

      {error &&
        (stale ? (
          <Alert
            color="yellow"
            title="This sign-in is older than these settings"
          >
            Your token was minted before xixo asked for the settings scopes, so
            it does not carry them. Sign out and back in and they will be there.
          </Alert>
        ) : (
          <Failed error={error} retry={refetch} />
        ))}

      {loading && !data && <Loader size="sm" color="var(--accent)" />}

      {GROUPS.map(({ level, heading }) => {
        const held = settings.filter((setting) => setting.level === level)

        if (held.length === 0) return null

        return (
          <Stack key={level} gap="var(--s3)">
            {heading && <h2 className="section-title">{heading}</h2>}
            <div className="panel">
              {held.map((setting) => (
                <div className="setting" key={setting.key}>
                  <div>
                    <div className="setting-name">{setting.label}</div>
                    {setting.note && (
                      <div className="setting-note">{setting.note}</div>
                    )}
                  </div>

                  <Choice
                    allowed={setting.allowed}
                    unit={setting.unit}
                    value={setting.value}
                    onPick={async (next) => {
                      await save.execute({ key: setting.key, value: next })
                      refetch()
                    }}
                  />
                </div>
              ))}
            </div>
          </Stack>
        )
      })}
    </div>
  )
}

function Choice({
  allowed,
  unit,
  value,
  onPick,
}: {
  allowed: readonly string[]
  unit?: string | null
  value: string
  onPick: (next: string) => void
}) {
  return (
    <div className="switcher" data-wide="true">
      {allowed.map((option) => (
        <button
          key={option}
          type="button"
          data-on={value === option}
          aria-pressed={value === option}
          onClick={() => onPick(option)}
        >
          {`${option}${unit ?? ''}`}
        </button>
      ))}
    </div>
  )
}
