import { Modal } from '@mantine/core'
import { IconCpu } from '@tabler/icons-react'
import type { CSSProperties } from 'react'

export interface Place {
  id: string | null
  key: string
  name: string
  host: string
  local: boolean
  folders: string[]
  services: Service[]
  git: boolean
}

export interface Service {
  kind: string
  port: number
}

export interface Held {
  type: string
  key: string
  machineId?: string | null
  settings: Record<string, unknown>
}

export interface Form {
  type?: string
  via?: string | null
  key?: string
  settings?: Record<string, string>
}

export const SERVERS: Record<string, string> = {
  ollama: 'Ollama',
  lmstudio: 'LM Studio',
}

function port(url: unknown) {
  try {
    return Number(new URL(`${url}`).port) || null
  } catch {
    return null
  }
}

export function addedAs(place: Place, service: Service, held: Held[]) {
  return held.find(
    (resource) =>
      resource.type === 'openai-compatible' &&
      resource.machineId === place.id &&
      port(resource.settings.base_url) === service.port,
  )
}

export function AddTo({
  place,
  held,
  administrator,
  onForm,
  onClose,
}: {
  place: Place
  held: Held[]
  administrator: boolean
  onForm: (form: Form) => void
  onClose: () => void
}) {
  return (
    <Modal
      opened
      onClose={onClose}
      title={`Add to ${place.name}`}
      size="lg"
      padding="var(--s5)"
    >
      <div className="addto">
        <p className="addto-quiet">
          {place.folders.length > 0
            ? `Every folder ${place.name} shares joins the catalog by itself.`
            : `${place.name} shares no folders yet. The link-up command names them.`}
          {place.services.length === 0 &&
            ` xixo found no model server on ${place.name}.`}
        </p>

        {place.services.length > 0 && (
          <section className="addto-part">
            <h3 className="label addto-label">Model servers it found</h3>
            <ul className="addto-list">
              {place.services.map((service) => {
                const label = SERVERS[service.kind] ?? service.kind
                const added = addedAs(place, service, held)

                return (
                  <li key={`${service.kind}-${service.port}`}>
                    <div className="addto-item" data-static="true">
                      <IconCpu size={18} />
                      <span className="addto-item-name">
                        {label}
                        <span className="addto-item-says">
                          {added
                            ? `added as ${added.key}`
                            : `port ${service.port}, added when the plan runs models`}
                        </span>
                      </span>
                    </div>
                  </li>
                )
              })}
            </ul>
          </section>
        )}

        {place.git && administrator && (
          <section className="addto-part">
            <h3 className="label addto-label">Kept on {place.name}</h3>
            <div className="addto-kinds">
              <button
                type="button"
                className="addto-kind"
                style={{ '--tone': 'var(--k-page)' } as CSSProperties}
                onClick={() => onForm({ type: 'repository', via: place.key })}
              >
                <span className="attach-dot" />A git repository xixo hosts
              </button>
            </div>
          </section>
        )}

        {!administrator && (
          <p className="addto-quiet">
            An administrator adds what lives on {place.name}.
          </p>
        )}
      </div>
    </Modal>
  )
}
