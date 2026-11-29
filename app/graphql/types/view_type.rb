# frozen_string_literal: true

module Types
  class ViewType < Types::BaseObject
    description "What a view of the catalog picks out."

    field :type, String, description: "xixo:file or xixo:note. Null lists files and notes."
    field :query, String
    field :slice, Types::SliceType
  end
end
