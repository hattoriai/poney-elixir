defmodule Poney.View.Lane do
  @moduledoc """
  A lane of a map: a column (a row when the map goes down) with a heading.
  `description` is a short line above `label`. `boundary`, when present,
  is the text of a dashed line drawn after the lane, such as "the network".
  """

  use Poney.Struct,
    fields: [
      id: :value,
      label: :value,
      description: :value,
      members: :value,
      boundary: :value
    ]

  @type t :: %__MODULE__{
          id: String.t(),
          label: String.t(),
          description: String.t() | nil,
          members: [String.t()],
          boundary: String.t() | nil
        }
end
