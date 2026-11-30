defmodule Poney.View.Timeline do
  @moduledoc """
  A Gantt chart or a trace of one timeline behavior: one row for each item,
  indented under its parent. `axis` is an optional text at the end of the
  axis, such as "time, from the records".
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
      timeline: :value,
      axis: :value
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
          timeline: String.t(),
          axis: String.t() | nil
        }
end
