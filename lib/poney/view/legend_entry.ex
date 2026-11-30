defmodule Poney.View.LegendEntry do
  @moduledoc """
  One line of a view's legend: what a colour (`tone`, as in §7) means in this view.
  """

  use Poney.Struct,
    fields: [
      tone: :value,
      label: :value
    ]

  @type t :: %__MODULE__{
          tone: String.t(),
          label: String.t()
        }
end
