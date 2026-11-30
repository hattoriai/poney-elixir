defmodule Poney.Model.TimelineTick do
  @moduledoc """
  A label on a timeline's axis, such as a date, a version or a commit.
  """

  use Poney.Struct,
    fields: [
      at: :value,
      label: :value
    ]

  @type t :: %__MODULE__{
          at: number(),
          label: String.t()
        }
end
