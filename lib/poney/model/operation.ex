defmodule Poney.Model.Operation do
  @moduledoc """
  What a class, an interface or an enumeration does (UML). `parameters` is
  written as in a diagram, such as `"order: Order, amount: Money"`.
  """

  use Poney.Struct,
    fields: [
      name: :value,
      parameters: :value,
      returns: :value,
      visibility: :value,
      static: :value,
      abstract: :value
    ]

  @type t :: %__MODULE__{
          name: String.t(),
          parameters: String.t() | nil,
          returns: String.t() | nil,
          visibility: String.t() | nil,
          static: boolean() | nil,
          abstract: boolean() | nil
        }
end
