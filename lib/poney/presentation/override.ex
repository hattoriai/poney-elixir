defmodule Poney.Presentation.Override do
  @moduledoc """
  A style override for one element. `badge` is a short tag drawn in the
  corner of a box, such as "frozen"; `line` (`"solid"`, `"dashed"`,
  `"dotted"`) is the pattern of one relationship's line.
  """

  use Poney.Struct,
    fields: [
      tone: :value,
      icon: :value,
      width: :value,
      height: :value,
      emphasis: :value,
      badge: :value,
      line: :value
    ]

  @type t :: %__MODULE__{
          tone: String.t() | nil,
          icon: String.t() | nil,
          width: number() | nil,
          height: number() | nil,
          emphasis: boolean() | nil,
          badge: String.t() | nil,
          line: String.t() | nil
        }
end
