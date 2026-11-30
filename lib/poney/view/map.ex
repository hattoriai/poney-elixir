defmodule Poney.View.Map do
  @moduledoc """
  A map (§6): a small, composed picture of how a dozen entities connect,
  for one explanation. Walkthrough scenes use it most.

  `lanes`, `groups`, `steps` and `details` make it read like a figure in a
  document: entities in columns with headings, frames with titles, numbered
  lines, and short lines of text in a box. `layout` has `"direction"`
  (`"right"` or `"down"`) and `"lines"` (`"curved"` or `"orthogonal"`).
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
      pass_through: :value,
      collapsed: :value,
      lanes: {:list, Poney.View.Lane},
      groups: {:list, Poney.View.Group},
      steps: :value,
      details: :value,
      layout: :value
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
          pass_through: [String.t()],
          collapsed: [String.t()],
          lanes: [Poney.View.Lane.t()],
          groups: [Poney.View.Group.t()],
          steps: [String.t()],
          details: %{optional(String.t()) => [String.t()]},
          layout: %{String.t() => String.t()}
        }
end
