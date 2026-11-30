defmodule Poney.Model.Multiplicity do
  @moduledoc """
  How many objects are at each end of an association, an aggregation or a
  composition (UML): `"1"`, `"0..1"`, `"*"`, `"1..*"`, `"2..5"`.
  """

  use Poney.Struct,
    fields: [
      source: :value,
      target: :value
    ]

  @type t :: %__MODULE__{
          source: String.t() | nil,
          target: String.t() | nil
        }
end
