Rails.application.routes.draw do
  if Rails.env.development?
    mount GraphiQL::Rails::Engine, at: "/graphiql", graphql_path: "/graphql"
  end

  mount Masks::Rails::Engine, at: "/auth", as: :masks

  if EmbeddedIssuer.on?
    mount Masks::Server::Engine, at: EmbeddedIssuer::PATH
  end

  post "/graphql", to: "graphql#execute"

  post "/passes", to: "passes#create"
  post "/uploads", to: "uploads#create"
  post "/uploads/direct", to: "uploads#start"
  post "/uploads/direct/:id", to: "uploads#finish"
  post "/uploads/direct/:id/parts/:number", to: "uploads#part"
  delete "/uploads/direct/:id", to: "uploads#abandon"
  post "/share", to: "shares#create"

  get "/references/:id/content", to: "content#show", as: :reference_content
  get "/references/:id/address", to: "content#address", as: :reference_address, constraints: { id: /\d{1,18}/ }
  get "/references/:id/stream", to: "content#segments", as: :reference_stream, constraints: { id: /\d{1,18}/ }
  get "/feeds/:id/content", to: "content#staged", as: :feed_content
  get "/albums/:key/cover", to: "content#cover", as: :album_cover
  get "/videos/:key/poster", to: "content#poster", as: :video_poster
  get "/episodes/:id/audio", to: "content#episode_audio", as: :episode_audio, constraints: { id: /\d{1,18}/ }
  get "/podcasts/:id/cover", to: "content#podcast_cover", as: :podcast_cover, constraints: { id: /\d{1,18}/ }
  get "/podcasts/found/:token/cover", to: "content#found_podcast_cover", as: :found_podcast_cover, constraints: { token: /[\w=-]{1,2000}/ }
  get "/cast(/:name)", to: "cast#show", as: :cast, format: false, constraints: { name: /(?:song|video|cover|episode)(?:\.[a-z0-9]{1,5})?/ }

  get "/link/uploads/:request", to: "link_uploads#show", as: :link_upload
  get "/link.sh", to: "links#script", as: :link_script, format: false
  get "/link/download/:file", to: "links#download", as: :link_download, format: false,
                              constraints: { file: /xixo-link-[a-z0-9]+-[a-z0-9]+|xixo-mac-reader|xixo-link[a-z@-]*\.(?:service|path|timer)|xixo-link\.plist|release\.(?:sigstore\.)?json/ }
  get "/link/builds", to: "links#builds", as: :link_builds
  post "/link/cli/device", to: "link_cli#device", as: :link_cli_device
  post "/link/cli/token", to: "link_cli#token", as: :link_cli_token
  post "/link/machines", to: "link_machines#create", as: :link_machines
  delete "/link/machines/:key", to: "link_machines#destroy", as: :link_machine, constraints: { key: /[a-z0-9][a-z0-9.-]*/ }
  post "/link/requests", to: "links#start", as: :link_requests
  post "/link/requests/token", to: "links#token", as: :link_request_token
  get "/link", to: "links#show", as: :link_status, constraints: ->(req) { req.authorization.present? }
  post "/link", to: "links#create", as: :link_up
  get "/resources/:id/connect", to: "resource_connections#show", as: :resource_connect
  get "/connect/callback", to: "resource_connections#callback", as: :resource_connect_callback

  scope "/git/:repository", constraints: { repository: /[a-z0-9][a-z0-9.-]{0,66}/ }, format: false do
    get "info/refs", to: "git#refs", as: :git_refs
    post "git-upload-pack", to: "git#upload_pack", as: :git_upload_pack
    post "git-receive-pack", to: "git#receive_pack", as: :git_receive_pack
  end

  get "/mcp", to: "mcp#stream"
  match "/mcp", to: "mcp#handle", via: %i[post delete]

  get "/.well-known/oauth-protected-resource(/mcp)", to: "front_door#resource", constraints: ->(req) { Tenant.front_door?(req.host) }
  get "/.well-known/oauth-protected-resource", to: "oauth_metadata#protected_resource"
  get "/.well-known/oauth-protected-resource/mcp", to: "oauth_metadata#protected_resource"

  mount MissionControl::Jobs::Engine, at: "/jobs"

  get "up" => "health#show", as: :health

  get "/.well-known/xixo", to: "front_door#service", constraints: ->(req) { Tenant.front_door?(req.host) }
  post "/xixos", to: "front_door#create", constraints: ->(req) { Tenant.front_door?(req.host) }
  root "front_door#show", constraints: ->(req) { Tenant.front_door?(req.host) }, as: :front_door
  root "home#index"

  get "*path", to: "home#index", constraints: ->(req) { !req.xhr? && req.format.html? }
end
