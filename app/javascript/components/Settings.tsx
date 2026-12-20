import { Alert, Loader } from '@mantine/core'
import type { Account } from '@masks/client'
import { IconActivity, IconHeartbeat } from '@tabler/icons-react'
import { Outlet } from 'react-router-dom'
import {
  OpenProblemsDocument,
  SetSettingDocument,
  SettingsDocument,
} from 'xixo'
import { useQuery } from 'xixo/react'
import { useTitle } from '../hooks/useTitle'
import { Face } from './Face'
import { Failed } from './Failed'
import { Line, Page, PickLine, Section } from './Grouped'
import { useAloud } from './Say'

export const ACCOUNT = { to: '/settings/account', name: 'Account' }

export function Settings() {
  return <Outlet />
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

  const { data } = useQuery(OpenProblemsDocument)
  const open = data?.problems?.length ?? 0
  const profile = (account as Account & { account_url?: string }).account_url
  const named = account.name ?? who

  return (
    <Page title="Account">
      <Section
        title="Signed in"
        note="Your name, photo, password, and passkeys live in masks."
      >
        <Line icon={<Face account={account} size={28} />} name={named} />
        {account.nickname && account.nickname !== named && (
          <Line name="Username" value={account.nickname} />
        )}
        {account.email && <Line name="Email" value={account.email} />}
        {tenant && <Line name="xixo" value={tenant} />}
        {profile && <Line tone="act" name="Manage account" href={profile} />}
      </Section>

      <Section label="This xixo">
        {data?.administrator && (
          <Line
            icon={<IconHeartbeat size={20} />}
            name="Health"
            label={
              open > 0
                ? `Health, ${open} open ${open === 1 ? 'problem' : 'problems'}`
                : undefined
            }
            value={open > 0 ? open.toLocaleString() : null}
            to="/settings/health"
          />
        )}
        <Line
          icon={<IconActivity size={20} />}
          name="Activity"
          to="/settings/activity"
        />
      </Section>

      <Section
        label="Sign out"
        note="Sign out everywhere ends every sign-in masks gave you."
      >
        <Line tone="danger" name="Sign out" onClick={logout} />
        <Line
          tone="danger"
          name="Sign out everywhere"
          onClick={logoutEverywhere}
        />
      </Section>
    </Page>
  )
}

const GROUPS = [
  {
    level: 'personal',
    heading: 'Just you',
    note: 'These follow you to every device you sign in on.',
  },
  { level: 'shared', heading: 'Everyone on this xixo' },
  { level: 'server', heading: 'This server' },
]

function optionSaid(option: string, unit?: string | null) {
  if (!unit)
    return `${option.charAt(0).toUpperCase()}${option.slice(1).replaceAll('_', ' ')}`

  return unit === '%' ? `${option}%` : `${option} ${unit.trim()}`
}

export function Preferences() {
  useTitle('Settings')

  const { data, loading, error, refetch } = useQuery(SettingsDocument)
  const save = useAloud(SetSettingDocument, 'That could not be changed.')

  const settings = data?.settings ?? []
  const stale = /does not carry settings:/.test(error?.message ?? '')

  return (
    <Page title="Settings">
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

      {GROUPS.map(({ level, heading, note }) => {
        const held = settings.filter((setting) => setting.level === level)

        if (held.length === 0) return null

        return (
          <Section key={level} title={heading} note={note}>
            {held.map((setting) => (
              <PickLine
                key={setting.key}
                name={setting.label}
                says={setting.note}
                value={setting.value}
                options={setting.allowed.map((option) => ({
                  value: option,
                  label: optionSaid(option, setting.unit),
                }))}
                onPick={async (next) => {
                  await save.execute({ key: setting.key, value: next })
                  refetch()
                }}
              />
            ))}
          </Section>
        )
      })}
    </Page>
  )
}
