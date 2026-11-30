defmodule Poney.Model.Timeline do
  @moduledoc """
  A timeline (§5.6.4): work over time. The tasks and milestones of a Gantt
  chart, the spans of a trace, or the history of a part of the code, change
  by change. `unit` says what a time counts, such as `"ms"`. On a
  `"linear"` scale, distance along the axis is time; on an `"ordinal"`
  scale, the distinct times are placed in order at equal steps. `ticks`
  label the axis. Items form a tree through their `parent`.
  """

  use Poney.Struct,
    fields: [
      kind: :value,
      id: :value,
      name: :value,
      summary: :value,
      description: :value,
      unit: :value,
      scale: :value,
      ticks: {:list, Poney.Model.TimelineTick},
      items: {:list, Poney.Model.TimelineItem}
    ]

  @type t :: %__MODULE__{
          kind: String.t(),
          id: String.t(),
          name: String.t(),
          summary: String.t(),
          description: String.t() | nil,
          unit: String.t() | nil,
          scale: String.t(),
          ticks: [Poney.Model.TimelineTick.t()],
          items: [Poney.Model.TimelineItem.t()]
        }
end
