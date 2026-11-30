defmodule Poney.View.Class do
  @moduledoc """
  A UML class diagram (§6): classes, interfaces and enumerations, with the
  relationships between them. With `show_members` false, each class is
  drawn as a name. `members` chooses, by class id, the attributes,
  operations and literals to draw; a class not listed draws all of them.
  """

  use Poney.Struct,
    fields: [
      id: :value,
      type: :value,
      title: :value,
      description: :value,
      category: :value,
      positions: :value,
      scope: :value,
      notes: :value,
      legend: {:list, Poney.View.LegendEntry},
      ext: :value,
      entities: :value,
      relationships: :value,
      show_members: :value,
      members: :value
    ]

  @type t :: %__MODULE__{
          id: String.t(),
          type: String.t(),
          title: String.t(),
          description: String.t(),
          category: String.t(),
          positions: %{optional(String.t()) => %{String.t() => number()}},
          scope: String.t() | nil,
          notes: [String.t()],
          legend: [Poney.View.LegendEntry.t()],
          ext: %{optional(String.t()) => term()},
          entities: [String.t()],
          relationships: [String.t()] | nil,
          show_members: boolean(),
          members: %{optional(String.t()) => [String.t()]}
        }
end
