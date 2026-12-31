# frozen_string_literal: true

module Types
  class EmailPreviewType < Types::BaseObject
    grants "xixo:catalog:read"

    description "What a list or a card shows of an email without opening it. Every part comes from the message " \
                "itself, so a preview never loads a remote image."

    field :sender, String, description: "The name of who sent it, or their address when the message gives no name."
    field :sender_address, String, description: "The address it was sent from."
    field :subject, String, description: "Its subject line."
    field :sent_at, GraphQL::Types::ISO8601DateTime, description: "When the email says it was sent."
    field :opening, String, description: "The first words of the message, without the text it quotes."
    field :attachments, Integer, null: false, description: "How many files are attached to it."
    field :bulk, Boolean, null: false,
          description: "True when the message was sent to many people at once: it offers a way to unsubscribe, " \
                       "or it comes from an address that takes no replies."
    field :messages, Integer, null: false,
          description: "How many messages its thread holds that this token can read, this one included."

    def messages
      dataloader.with(Sources::ThreadSizes, context[:grant]&.speaks_for).load(object)
    end
  end
end
