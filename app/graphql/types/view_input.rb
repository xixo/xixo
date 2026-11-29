# frozen_string_literal: true

module Types
  class ViewInput < Types::BaseInputObject
    description "What a view of the catalog picks out: a type, a search, and a slice, the way the catalog's type " \
                "menu, search box, and filter chips narrow the list. Every part is optional."

    argument :type, String, required: false,
             description: "xixo:file or xixo:note. Left off, the view lists files and notes."
    argument :query, String, required: false, description: "A search, the way you would type it in the bar."
    argument :slice, Types::SliceInput, required: false
  end
end
