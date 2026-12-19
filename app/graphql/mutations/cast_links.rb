# frozen_string_literal: true

module Mutations
  class CastLinks < BaseMutation
    description "Makes links a speaker or a TV can open without signing in. Each link opens one song or one " \
                "cover, and lasts six hours. xixo checks that the person who made it can still read the file " \
                "every time the link is opened."

    argument :paths, [ String ], required: true,
             description: "The contentUrl of a song, the thumbnailUrl of an item, or the artUrl of an album. " \
                          "Up to #{CastLink::MOST}."

    field :links, [ Types::CastLinkType ], null: false,
          description: "One link for each path that is a song or a cover the caller can read. Other paths are left out."

    def resolve(paths:)
      refused("Ask for #{CastLink::MOST} links or fewer at a time.") if paths.size > CastLink::MOST

      links = CastLink.for(paths, context[:grant])
      AuditEvent.record(
        channel: "graphql", action: "cast_links", status: "ok", grant: context[:grant],
        context: Current.audit,
        told: "made #{links.size} #{'link'.pluralize(links.size)} for a speaker",
        arguments: { "paths" => links.map(&:path) }
      )

      { links: links }
    end
  end
end
