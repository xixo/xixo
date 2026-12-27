import {
  IconCheck,
  IconChevronDown,
  IconChevronLeft,
  IconChevronRight,
  IconSelector,
} from '@tabler/icons-react'
import type { ComponentType, ReactNode } from 'react'
import { Link } from 'react-router-dom'

export function Page({
  title,
  back,
  action,
  children,
}: {
  title: string
  back?: { to: string; name: string }
  action?: ReactNode
  children: ReactNode
}) {
  return (
    <div className="inset-page">
      <header className="inset-head">
        {back && (
          <Link to={back.to} className="inset-back">
            <IconChevronLeft size={20} />
            {back.name}
          </Link>
        )}
        <h1>{title}</h1>
        {action && <div className="inset-action">{action}</div>}
      </header>
      {children}
    </div>
  )
}

export function Section({
  title,
  icon,
  label,
  note,
  children,
}: {
  title?: string
  icon?: ReactNode
  label?: string
  note?: ReactNode
  children: ReactNode
}) {
  return (
    <section className="inset" aria-label={label ?? title}>
      {title && (
        <h2 className="inset-title">
          {icon}
          {title}
        </h2>
      )}
      <div className="inset-rows">{children}</div>
      {note && <div className="inset-note">{note}</div>}
    </section>
  )
}

interface Shown {
  icon?: ReactNode
  name: ReactNode
  says?: ReactNode
  badge?: string | null
  value?: ReactNode
  tone?: 'act' | 'danger'
  trouble?: boolean
  faded?: boolean
  on?: boolean
}

function Inside({
  icon,
  name,
  says,
  badge,
  value,
  on,
  children,
}: Shown & { children?: ReactNode }) {
  return (
    <>
      {icon && <span className="line-icon">{icon}</span>}
      <span className="line-main">
        <span className="line-name">
          {name}
          {badge && <span className="line-badge">{badge}</span>}
        </span>
        {says && <span className="line-says">{says}</span>}
      </span>
      {value !== undefined && value !== null && (
        <span className="line-value">{value}</span>
      )}
      {on !== undefined && (
        <IconCheck
          className="line-check"
          data-on={on}
          size={18}
          stroke={2.4}
          aria-hidden
        />
      )}
      {children}
    </>
  )
}

export function Line({
  to,
  href,
  onClick,
  label,
  disabled,
  children,
  ...shown
}: Shown & {
  to?: string
  href?: string
  onClick?: () => void
  label?: string
  disabled?: boolean
  children?: ReactNode
}) {
  const held = {
    className: 'line',
    'data-tone': shown.tone,
    'data-trouble': shown.trouble,
    'data-faded': shown.faded,
    'aria-label': label,
  }
  const onward = shown.tone === undefined && shown.on === undefined
  const inside = (
    <Inside {...shown}>
      {children}
      {onward && (to || onClick) && (
        <IconChevronRight className="line-onward" size={18} aria-hidden />
      )}
    </Inside>
  )

  if (to)
    return (
      <Link to={to} {...held}>
        {inside}
      </Link>
    )
  if (href)
    return (
      <a href={href} {...held}>
        {inside}
      </a>
    )
  if (onClick)
    return (
      <button
        type="button"
        {...held}
        disabled={disabled}
        aria-pressed={shown.on}
        onClick={onClick}
      >
        {inside}
      </button>
    )

  return <div {...held}>{inside}</div>
}

export function PickLine({
  name,
  value,
  options,
  onPick,
  disabled,
  ...shown
}: Omit<Shown, 'name' | 'value'> & {
  name: string
  value: string
  options: { value: string; label: string }[]
  onPick: (next: string) => void
  disabled?: boolean
}) {
  const chosen = options.find((option) => option.value === value)

  return (
    <label className="line line-pick">
      <Inside {...shown} name={name}>
        <span className="line-value line-chosen">
          {chosen?.label ?? value}
          <IconChevronDown size={16} aria-hidden />
        </span>
        <select
          aria-label={name}
          value={value}
          disabled={disabled}
          onChange={(event) => onPick(event.currentTarget.value)}
        >
          {!chosen && <option value={value}>{value}</option>}
          {options.map((option) => (
            <option key={option.value} value={option.value}>
              {option.label}
            </option>
          ))}
        </select>
      </Inside>
    </label>
  )
}

export function Pick({
  name,
  icon,
  value,
  options,
  on,
  onPick,
}: {
  name: string
  icon: ReactNode
  value: string
  options: { value: string; label: string; short?: string }[]
  on?: boolean
  onPick: (next: string) => void
}) {
  const chosen = options.find((option) => option.value === value)

  return (
    <label className="pick" data-on={on}>
      {icon}
      <span className="pick-shown">
        {chosen?.short ?? chosen?.label ?? value}
      </span>
      <IconSelector size={14} aria-hidden />
      <select
        aria-label={name}
        value={value}
        onChange={(event) => onPick(event.currentTarget.value)}
      >
        {!chosen && <option value={value}>{value}</option>}
        {options.map((option) => (
          <option key={option.value} value={option.value}>
            {option.label}
          </option>
        ))}
      </select>
    </label>
  )
}

export function Nothing({
  icon: Icon,
  title,
  children,
}: {
  icon: ComponentType<{ size?: number; stroke?: number }>
  title: string
  children?: ReactNode
}) {
  return (
    <div className="nothing">
      <Icon size={44} stroke={1.5} />
      <h2>{title}</h2>
      {children && <p>{children}</p>}
    </div>
  )
}
