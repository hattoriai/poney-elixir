defmodule Poney.Walkthrough.Option do
  @moduledoc """
  An option a design considered and did not choose: its title, why, and a
  view when a picture helps.
  """

  use Poney.Struct,
    fields: [
      title: :value,
      text: :value,
      view: :value
    ]

  @type t :: %__MODULE__{
          title: String.t(),
          text: String.t(),
          view: String.t() | nil
        }
end
