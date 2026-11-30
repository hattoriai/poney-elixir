defmodule Poney.Model.TimelineItem do
  @moduledoc """
  An item of a timeline: a task, a span or a part of the code. Without
  `end`, it is a milestone, one point in time; an `ongoing` item has not
  ended. `parent` is the item it is part of, `entity` the entity that does
  the work, and `events` the moments on its row.
  """

  use Poney.Struct,
    fields: [
      id: :value,
      label: :value,
      start: :value,
      end: :value,
      ongoing: :value,
      events: {:list, Poney.Model.TimelineEvent},
      parent: :value,
      source: :value,
      entity: :value,
      milestone: :value,
      description: :value
    ]

  @type t :: %__MODULE__{
          id: String.t(),
          label: String.t(),
          start: number(),
          end: number() | nil,
          ongoing: boolean() | nil,
          events: [Poney.Model.TimelineEvent.t()],
          parent: String.t() | nil,
          source: String.t() | nil,
          entity: String.t() | nil,
          milestone: String.t() | nil,
          description: String.t() | nil
        }
end
