# frozen_string_literal: true

module Types
  class StackFrameInput < Types::BaseInputObject
    description "One step of the code that led to an error in an app."

    argument :file, String, required: true, description: "The file, or the address of a built file."
    argument :line, Integer, required: false, description: "The line in the file."
    argument :column, Integer, required: false, description: "The column in the line. A built file needs it, since it holds one long line."
    argument :function, String, required: false, description: "The function."
  end
end
