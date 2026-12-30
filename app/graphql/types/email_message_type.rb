module Types
  class EmailMessageType < Types::BaseObject
    grants "xixo:catalog:read"

    description "An email made ready to read. xixo reads the message from its copy in storage, or from its mailbox " \
                "when it has no copy at hand. It removes scripts, forms, and anything else that could run or send " \
                "data, and keeps remote images out unless they are asked for."

    field :html, String, null: false,
          description: "A whole HTML page to show in a sandbox. Its Content-Security-Policy lets it load nothing " \
                       "from the network, except remote images when they were asked for."
    field :remote_images, Integer, null: false, description: "How many images the email loads from the web."
  end
end
