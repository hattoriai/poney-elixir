defmodule Poney.Model.Attribute do
  @moduledoc """
  What a class, an interface or an enumeration holds (UML). `visibility` is
  `"public"`, `"protected"`, `"private"` or `"package"`.
  """

  use Poney.Struct,
    fields: [
      name: :value,
      type: :value,
      visibility: :value,
      static: :value
    ]

  @type t :: %__MODULE__{
          name: String.t(),
          type: String.t() | nil,
          visibility: String.t() | nil,
          static: boolean() | nil
        }
end
