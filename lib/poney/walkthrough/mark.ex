defmodule Poney.Walkthrough.Mark do
  @moduledoc """
  A mark: the element `ref` is `"new"`, `"changed"` or `"removed"` in the
  change. The two models (`before` and the document's model) give the
  state; a mark adds a `note`, or marks as changed an element whose
  description is the same in both models (its code changed).
  """

  use Poney.Struct,
    fields: [
      ref: :value,
      state: :value,
      note: :value
    ]

  @type t :: %__MODULE__{
          ref: String.t(),
          state: String.t(),
          note: String.t() | nil
        }
end
