defmodule Poney.Walkthrough do
  @moduledoc """
  A walkthrough (§5.8): a story that explains one change (`kind: "change"`),
  a tour of code as it is (`kind: "tour"`), or a design for a change before
  its code exists (`kind: "design"`). Its scenes come in reading order.
  `marks` say what the change adds, changes or removes; `removed` holds the
  elements the change removes, to draw them as they were. A design lists the
  `options` it considered and did not choose.
  """

  use Poney.Struct,
    fields: [
      id: :value,
      kind: :value,
      title: :value,
      summary: :value,
      source: Poney.Walkthrough.Source,
      story: Poney.Walkthrough.Story,
      overview: :value,
      verdict: Poney.Walkthrough.Verdict,
      marks: {:list, Poney.Walkthrough.Mark},
      options: {:list, Poney.Walkthrough.Option},
      removed: Poney.Walkthrough.Removed,
      scenes: {:list, Poney.Scene}
    ]

  @type t :: %__MODULE__{
          id: String.t(),
          kind: String.t(),
          title: String.t(),
          summary: String.t(),
          source: Poney.Walkthrough.Source.t() | nil,
          story: Poney.Walkthrough.Story.t(),
          overview: String.t() | nil,
          verdict: Poney.Walkthrough.Verdict.t() | nil,
          marks: [Poney.Walkthrough.Mark.t()],
          options: [Poney.Walkthrough.Option.t()],
          removed: Poney.Walkthrough.Removed.t(),
          scenes: [Poney.Scene.t()]
        }
end
