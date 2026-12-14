# frozen_string_literal: true

module Types
  class RecordingType < Types::BaseObject
    grants "xixo:catalog:read"

    description "What a machine's extraction and the analysis found out about an audio or video file."

    field :duration, Float, description: "Its length in seconds."
    field :recorded_at, GraphQL::Types::ISO8601DateTime,
          description: "When it was recorded, from the Voice Memos app or the file's own date tag."
    field :transcript, String,
          description: "What is said in it, a timestamp on each line, as [00:01:04] Order the seed. From the Voice Memos " \
                       "app's own transcript when the file carries one, otherwise from the transcription model."
    field :folder, String, description: "The folder it is in in the Voice Memos app."
    field :deleted, Boolean, null: false,
          description: "Whether the Voice Memos app has it in Recently Deleted, where it stays for thirty days."
    field :memo, Boolean, null: false,
          description: "Whether it is a voice memo: tagged voice memo, in a Voice Memos folder, or read from the Voice Memos app."
  end
end
