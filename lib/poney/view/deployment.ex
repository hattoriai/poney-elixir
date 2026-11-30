defmodule Poney.View.Deployment do
  @moduledoc """
  A deployment diagram (§6): where software runs. `nodes` are deployment
  nodes, each drawn as a frame inside its parent node. Each entity is
  drawn inside the node it is `deployed-on`. Without `entities`, the
  view shows everything deployed on a shown node; without
  `relationships`, every relationship between shown entities.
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
      nodes: :value,
      entities: :value,
      relationships: :value,
      collapsed: :value,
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
          nodes: [String.t()],
          entities: [String.t()] | nil,
          relationships: [String.t()] | nil,
          collapsed: [String.t()],
          layout: %{String.t() => String.t()}
        }
end
