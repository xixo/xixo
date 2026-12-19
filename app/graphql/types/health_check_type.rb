# frozen_string_literal: true

module Types
  class HealthCheckType < Types::BaseObject
    grants "xixo:settings:read"

    description "One thing xixo needs to work, and whether it works now."

    field :name, String, null: false,
          description: "database, search, queue, worker, machines, or models. A server with several tenants leaves out search, queue, " \
                       "and worker, since its tenants share them. machines and models are left out when there are none."
    field :passing, Boolean, null: false, description: "Whether it works now. machines and models pass while one of them answers."
    field :detail, String, description: "Which machines or model servers are away. Empty when none is."
  end
end
