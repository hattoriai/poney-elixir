defmodule Poney.Model.TimelineEvent do
  @moduledoc """
  A moment on a timeline item's row. `state` (`"new"`, `"changed"` or
  `"removed"`) says what it did to the item. `walkthrough` and `scene`
  link it to the walkthrough, and the scene, that explain it.
  """

  use Poney.Struct,
    fields: [
      at: :value,
      label: :value,
      state: :value,
      walkthrough: :value,
      scene: :value
    ]

  @type t :: %__MODULE__{
          at: number(),
          label: String.t() | nil,
          state: String.t() | nil,
          walkthrough: String.t() | nil,
          scene: String.t() | nil
        }
end
